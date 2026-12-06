package com.py.wallet.service;

import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.wallet.entity.PyWalletRechargeRequestEntity;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletRechargeRequestRepository;
import com.py.wallet.repository.PyWalletTransactionRepository;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@Service
public class PyWalletService {

    public static final double COST_PER_DEMAT_SLOT = 500.0;
    private static final DateTimeFormatter TXN_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private PyWalletTransactionRepository transactionRepository;

    @Autowired(required = false)
    private PyWalletRechargeRequestRepository rechargeRequestRepository;

    public boolean isOwnerExempt(PyUser user) {
        if (user == null) return false;
        if (user.getRole() == PyUser.Role.SUPER_ADMIN) return true;
        if (Long.valueOf(1L).equals(user.getId()) || Long.valueOf(2L).equals(user.getId())) return true;
        String digits = user.getPhoneNumber() == null ? "" : user.getPhoneNumber().replaceAll("\\D", "");
        return digits.endsWith("9553382135") || digits.endsWith("9390076827");
    }

    public boolean hasSufficientBalanceForSlot(PyUser user) {
        if (isOwnerExempt(user)) return true;
        return user.getWalletBalance() >= COST_PER_DEMAT_SLOT;
    }

    public int calculateAvailableSlots(PyUser user) {
        if (isOwnerExempt(user)) return 999;
        return (int) Math.floor(user.getWalletBalance() / COST_PER_DEMAT_SLOT);
    }

    public Map<String, Object> getWalletSummary(PyUser user) {
        double bal = user.getWalletBalance();
        boolean owner = isOwnerExempt(user);
        List<Map<String, Object>> txns = transactionRepository
                .findTop50ByPyUserIdOrderByCreatedAtDesc(user.getId())
                .stream()
                .map(t -> {
                    Map<String, Object> m = new LinkedHashMap<>();
                    m.put("id", "TXN_" + t.getId());
                    m.put("title", t.getTitle());
                    m.put("type", t.getType());
                    m.put("amount", t.getAmount());
                    m.put("balanceAfter", t.getBalanceAfter());
                    m.put("utr", t.getReferenceId());
                    m.put("assignedIp", owner ? t.getAssignedIp() : (t.getAssignedIp() != null && !t.getAssignedIp().isBlank() ? "Protected Pool IP" : null));
                    m.put("date", t.getCreatedAt() != null ? t.getCreatedAt().format(TXN_FMT) : "");
                    m.put("status", "CONFIRMED");
                    return m;
                })
                .toList();

        double pendingAmount = 0.0;
        List<Map<String, Object>> pendingList = List.of();
        if (rechargeRequestRepository != null) {
            var allReqs = rechargeRequestRepository.findByPyUserIdOrderByCreatedAtDesc(user.getId());
            pendingAmount = allReqs.stream()
                    .filter(r -> "PENDING".equalsIgnoreCase(r.getStatus()))
                    .mapToDouble(r -> r.getAmount() != null ? r.getAmount() : 0.0)
                    .sum();
            pendingList = allReqs.stream().limit(20).map(this::mapRechargeRequest).toList();
        }

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("userId", user.getId());
        summary.put("balance", bal);
        summary.put("pendingAmount", pendingAmount);
        summary.put("pendingRequests", pendingList);
        summary.put("costPerSlot", COST_PER_DEMAT_SLOT);
        summary.put("availableSlots", calculateAvailableSlots(user));
        summary.put("isOwnerExempt", owner);
        summary.put("transactions", txns);
        return summary;
    }

    private Map<String, Object> mapRechargeRequest(PyWalletRechargeRequestEntity r) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", r.getId());
        m.put("pyUserId", r.getPyUserId());
        m.put("userFullName", r.getUserFullName());
        m.put("userPhone", r.getUserPhone());
        m.put("amount", r.getAmount());
        m.put("method", r.getMethod());
        m.put("utr", r.getUtr());
        m.put("status", r.getStatus());
        m.put("adminRemarks", r.getAdminRemarks());
        m.put("date", r.getCreatedAt() != null ? r.getCreatedAt().format(TXN_FMT) : "");
        m.put("reviewedDate", r.getReviewedAt() != null ? r.getReviewedAt().format(TXN_FMT) : "");
        return m;
    }

    /**
     * Clients CANNOT instant-credit themselves without Owner payment verification.
     * Regular clients create a PENDING request with a valid UPI UTR; only Owner/SUPER_ADMIN
     * approval (or Owner direct top-up) increases walletBalance.
     */
    @Transactional
    public Map<String, Object> submitOrProcessRecharge(PyUser user, double amount, String method, String utr) {
        if (amount <= 0 || amount > 500000) {
            throw new IllegalArgumentException("Recharge amount must be between ₹1 and ₹5,00,000");
        }

        if (isOwnerExempt(user)) {
            return directCreditUser(user, amount, method != null ? method : "Owner Direct", utr);
        }

        String cleanUtr = utr == null ? "" : utr.trim();
        if (cleanUtr.length() < 8 || cleanUtr.toUpperCase().startsWith("AUTO") || cleanUtr.contains("PENDING")) {
            throw new IllegalArgumentException(
                    "Please complete the UPI QR payment and enter your valid 12-digit UPI UTR / Reference Number (minimum 8 characters).");
        }
        if (rechargeRequestRepository != null
                && rechargeRequestRepository.existsByUtrIgnoreCaseAndStatusNot(cleanUtr, "REJECTED")) {
            throw new IllegalArgumentException(
                    "This UTR (" + cleanUtr + ") has already been submitted. Wait for Owner verification.");
        }

        PyWalletRechargeRequestEntity req = new PyWalletRechargeRequestEntity();
        req.setPyUserId(user.getId());
        req.setUserFullName(user.getFullName());
        req.setUserPhone(user.getPhoneNumber());
        req.setAmount(amount);
        req.setMethod(method != null && !method.isBlank() ? method : "PhonePe UPI QR");
        req.setUtr(cleanUtr);
        req.setStatus("PENDING");
        if (rechargeRequestRepository != null) {
            rechargeRequestRepository.save(req);
        }

        Map<String, Object> summary = getWalletSummary(user);
        summary.put("approvalStatus", "PENDING_APPROVAL");
        return summary;
    }

    @Transactional
    public Map<String, Object> directCreditUser(PyUser user, double amount, String method, String referenceId) {
        double updated = user.getWalletBalance() + amount;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Wallet Credit via " + (method != null && !method.isBlank() ? method : "Owner Approved UPI"));
        txn.setType("CREDIT");
        txn.setAmount(amount);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(referenceId);
        transactionRepository.save(txn);

        Map<String, Object> summary = getWalletSummary(user);
        summary.put("approvalStatus", "APPROVED");
        return summary;
    }

    public List<Map<String, Object>> getAllRechargeRequestsForOwner() {
        if (rechargeRequestRepository == null) return List.of();
        return rechargeRequestRepository.findAllByOrderByCreatedAtDesc()
                .stream()
                .map(this::mapRechargeRequest)
                .toList();
    }

    @Transactional
    public Map<String, Object> approveRechargeRequest(Long requestId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only the Platform Owner can confirm and credit wallet recharges");
        }
        PyWalletRechargeRequestEntity req = rechargeRequestRepository.findById(requestId)
                .orElseThrow(() -> new IllegalArgumentException("Recharge request not found: " + requestId));
        if (!"PENDING".equalsIgnoreCase(req.getStatus())) {
            throw new IllegalStateException("Request is already " + req.getStatus());
        }
        PyUser targetUser = pyUserRepository.findById(req.getPyUserId())
                .orElseThrow(() -> new IllegalArgumentException("Target user not found"));

        req.setStatus("APPROVED");
        req.setReviewedBy(owner.getId());
        req.setReviewedAt(LocalDateTime.now());
        req.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Payment verified & credited");
        rechargeRequestRepository.save(req);

        directCreditUser(targetUser, req.getAmount(), req.getMethod() + " (UTR: " + req.getUtr() + ")", req.getUtr());
        return mapRechargeRequest(req);
    }

    @Transactional
    public Map<String, Object> rejectRechargeRequest(Long requestId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only the Platform Owner can reject wallet recharge requests");
        }
        PyWalletRechargeRequestEntity req = rechargeRequestRepository.findById(requestId)
                .orElseThrow(() -> new IllegalArgumentException("Recharge request not found: " + requestId));
        if (!"PENDING".equalsIgnoreCase(req.getStatus())) {
            throw new IllegalStateException("Request is already " + req.getStatus());
        }
        req.setStatus("REJECTED");
        req.setReviewedBy(owner.getId());
        req.setReviewedAt(LocalDateTime.now());
        req.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Payment not received in PhonePe / Bank");
        rechargeRequestRepository.save(req);
        return mapRechargeRequest(req);
    }

    @Transactional
    public double deductSlotFee(PyUser user, String broker, String clientId, String assignedIp) {
        if (isOwnerExempt(user)) {
            return user.getWalletBalance();
        }
        double current = user.getWalletBalance();
        if (current < COST_PER_DEMAT_SLOT) {
            throw new IllegalStateException(
                    "Insufficient wallet balance (₹" + String.format("%.2f", current)
                            + "). Please add ₹500 to unlock a Demat account.");
        }
        double updated = current - COST_PER_DEMAT_SLOT;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Demat Account Slot: " + broker + " (" + clientId + ")");
        txn.setType("DEBIT");
        txn.setAmount(COST_PER_DEMAT_SLOT);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(clientId);
        txn.setAssignedIp(assignedIp);
        transactionRepository.save(txn);

        return updated;
    }
}
