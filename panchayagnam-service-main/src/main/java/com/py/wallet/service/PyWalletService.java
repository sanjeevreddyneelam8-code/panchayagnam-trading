package com.py.wallet.service;

import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletTransactionRepository;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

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

    public boolean isOwnerExempt(PyUser user) {
        if (user == null) return false;
        if (user.getRole() == PyUser.Role.SUPER_ADMIN) return true;
        String digits = user.getPhoneNumber() == null ? "" : user.getPhoneNumber().replaceAll("\\D", "");
        return digits.endsWith("9553382135");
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
                    m.put("assignedIp", t.getAssignedIp());
                    m.put("date", t.getCreatedAt() != null ? t.getCreatedAt().format(TXN_FMT) : "");
                    m.put("status", "CONFIRMED");
                    return m;
                })
                .toList();

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("userId", user.getId());
        summary.put("balance", bal);
        summary.put("costPerSlot", COST_PER_DEMAT_SLOT);
        summary.put("availableSlots", calculateAvailableSlots(user));
        summary.put("isOwnerExempt", owner);
        summary.put("transactions", txns);
        return summary;
    }

    @Transactional
    public Map<String, Object> rechargeWallet(PyUser user, double amount, String method, String referenceId) {
        if (amount <= 0 || amount > 500000) {
            throw new IllegalArgumentException("Recharge amount must be between ₹1 and ₹5,00,000");
        }
        double updated = user.getWalletBalance() + amount;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Wallet Credit via " + (method != null && !method.isBlank() ? method : "UPI"));
        txn.setType("CREDIT");
        txn.setAmount(amount);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(referenceId);
        transactionRepository.save(txn);

        return getWalletSummary(user);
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
                            + "). Please add ₹500 to unlock a Demat account & Static IP.");
        }
        double updated = current - COST_PER_DEMAT_SLOT;
        user.setWalletBalance(updated);
        pyUserRepository.save(user);

        PyWalletTransactionEntity txn = new PyWalletTransactionEntity();
        txn.setPyUserId(user.getId());
        txn.setTitle("Demat + Static IP Slot: " + broker + " (" + clientId + ")");
        txn.setType("DEBIT");
        txn.setAmount(COST_PER_DEMAT_SLOT);
        txn.setBalanceAfter(updated);
        txn.setReferenceId(clientId);
        txn.setAssignedIp(assignedIp);
        transactionRepository.save(txn);

        return updated;
    }
}
