package com.py.controller;

import com.py.common.dto.ApiResponse;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyCopyTradingChildAccountRepository;
import com.py.entity.PySubscription;
import com.py.entity.PyUser;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.repo.PySubscriptionRepository;
import com.py.repo.PyUserRepository;
import com.py.wallet.entity.PyWalletRechargeRequestEntity;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletRechargeRequestRepository;
import com.py.wallet.repository.PyWalletTransactionRepository;
import com.py.wallet.service.PyWalletService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Duration;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;

@RestController
@RequestMapping("/api/v1/owner")
@PreAuthorize("hasRole('SUPER_ADMIN')")
@Tag(name = "Owner Admin Control Center", description = "Platform Owner visibility & access control over all clients, payments, Demats, and Static IPs")
public class PyOwnerAdminController {

    private static final DateTimeFormatter FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired
    private PySubscriptionRepository pySubscriptionRepository;

    @Autowired
    private PyWalletTransactionRepository walletTransactionRepository;

    @Autowired(required = false)
    private PyWalletRechargeRequestRepository rechargeRequestRepository;

    @Autowired
    private PyWalletService walletService;

    @Autowired(required = false)
    private PyBrokerIpConfigService ipConfigService;

    @Autowired(required = false)
    private PyCopyTradingChildAccountRepository childAccountRepository;

    @Autowired(required = false)
    private BCryptPasswordEncoder passwordEncoder;

    @Autowired(required = false)
    private com.py.service.PySubscriptionLifecycleService subscriptionLifecycleService;

    @PersistenceContext
    private EntityManager entityManager;

    private PyUser requireOwnerCaller() {
        PyUser caller = walletService.resolveAuthenticatedUser();
        if (caller != null && walletService.isOwnerExempt(caller)) {
            return caller;
        }
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        boolean hasSuperAdminRole = auth != null && auth.isAuthenticated()
                && auth.getAuthorities().stream()
                        .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority())
                                || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
        if (hasSuperAdminRole) {
            for (PyUser u : pyUserRepository.findAll()) {
                if (walletService.isOwnerExempt(u)) {
                    return u;
                }
            }
            if (caller != null) {
                return caller;
            }
        }
        return null;
    }

    private boolean isOwnerAuthorized() {
        if (requireOwnerCaller() != null) {
            return true;
        }
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        return auth != null && auth.isAuthenticated()
                && !"anonymousUser".equalsIgnoreCase(auth.getName())
                && auth.getAuthorities().stream()
                        .anyMatch(a -> "ROLE_SUPER_ADMIN".equalsIgnoreCase(a.getAuthority())
                                || "SUPER_ADMIN".equalsIgnoreCase(a.getAuthority()));
    }

    @GetMapping("/clients")
    @Operation(summary = "Owner: Full Client Directory with Wallets, Payments, Demats, Subscriptions & IPs")
    public ResponseEntity<?> listAllClientsOverview() {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }

        List<PyUser> allUsers = pyUserRepository.findAll();
        allUsers.sort((a, b) -> Long.compare(
                b.getId() != null ? b.getId() : 0L,
                a.getId() != null ? a.getId() : 0L));

        Map<Long, List<PyBrokerAccountEntity>> accountsByUser = new HashMap<>();
        int totalDemats = 0;
        int dematsWithIp = 0;
        int dematsWithoutIp = 0;
        for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findAllWithUser()) {
            if (acc.getPyUser() == null || acc.getPyUser().getId() == null) continue;
            accountsByUser.computeIfAbsent(acc.getPyUser().getId(), k -> new ArrayList<>()).add(acc);
            totalDemats++;
            String regIp = acc.getBrokerRegisteredIp();
            if (regIp != null && !regIp.isBlank()
                    && !"NONE".equalsIgnoreCase(regIp)
                    && !"WITHOUT_IP".equalsIgnoreCase(regIp)) {
                dematsWithIp++;
            } else {
                dematsWithoutIp++;
            }
        }

        Map<Long, List<PyWalletTransactionEntity>> txnsByUser = new HashMap<>();
        for (PyWalletTransactionEntity txn : walletTransactionRepository.findAll()) {
            if (txn.getPyUserId() == null) continue;
            txnsByUser.computeIfAbsent(txn.getPyUserId(), k -> new ArrayList<>()).add(txn);
        }

        Map<Long, List<PyWalletRechargeRequestEntity>> reqsByUser = new HashMap<>();
        int totalPendingUtrCount = 0;
        double totalPendingUtrAmount = 0.0;
        if (rechargeRequestRepository != null) {
            for (PyWalletRechargeRequestEntity req : rechargeRequestRepository.findAllByOrderByCreatedAtDesc()) {
                if (req.getPyUserId() == null) continue;
                reqsByUser.computeIfAbsent(req.getPyUserId(), k -> new ArrayList<>()).add(req);
                if ("PENDING".equalsIgnoreCase(req.getStatus())) {
                    totalPendingUtrCount++;
                    totalPendingUtrAmount += req.getAmount() != null ? req.getAmount() : 0.0;
                }
            }
        }

        Map<Long, PySubscription> latestSubByUser = new HashMap<>();
        for (PySubscription sub : pySubscriptionRepository.findAll()) {
            if (sub.getPyUser() == null || sub.getPyUser().getId() == null) continue;
            Long uid = sub.getPyUser().getId();
            PySubscription existing = latestSubByUser.get(uid);
            if (existing == null || (sub.getCreatedAt() != null
                    && (existing.getCreatedAt() == null || sub.getCreatedAt().isAfter(existing.getCreatedAt())))) {
                latestSubByUser.put(uid, sub);
            }
        }

        int totalClients = 0;
        int activeClients = 0;
        int blockedClients = 0;
        double totalWalletLiquidity = 0.0;
        double totalCreditedAll = 0.0;

        List<Map<String, Object>> clientRows = new ArrayList<>();
        LocalDateTime now = LocalDateTime.now();

        for (PyUser u : allUsers) {
            boolean isOwnerUser = walletService.isOwnerExempt(u);
            if (!isOwnerUser) {
                totalClients++;
                if (Boolean.TRUE.equals(u.getIsActive())) activeClients++;
                else blockedClients++;
                totalWalletLiquidity += u.getWalletBalance();
            }

            List<PyBrokerAccountEntity> uAccs = accountsByUser.getOrDefault(u.getId(), List.of());
            Set<String> uniqueIps = new LinkedHashSet<>();
            List<Map<String, Object>> accDtos = new ArrayList<>();
            for (PyBrokerAccountEntity a : uAccs) {
                String cleanIp = (a.getBrokerRegisteredIp() != null && !a.getBrokerRegisteredIp().isBlank())
                        ? a.getBrokerRegisteredIp().split(":")[0].trim()
                        : "";
                if (!cleanIp.isEmpty() && !"WITHOUT_IP".equalsIgnoreCase(cleanIp) && !"NONE".equalsIgnoreCase(cleanIp)) {
                    uniqueIps.add(cleanIp);
                }
                Map<String, Object> am = new LinkedHashMap<>();
                am.put("id", a.getId());
                am.put("clientId", a.getClientId());
                am.put("userName", a.getUserName());
                am.put("brokerType", a.getBrokerType() != null ? a.getBrokerType().name() : "");
                am.put("ip", cleanIp);
                am.put("active", Boolean.TRUE.equals(a.getActive()));
                am.put("isOwn", Boolean.TRUE.equals(a.getIsOwn()));
                am.put("lastLoginStatus", a.getLastLoginStatus());
                am.put("lastLoginError", a.getLastLoginError());
                accDtos.add(am);
            }

            List<PyWalletTransactionEntity> uTxns = new ArrayList<>(txnsByUser.getOrDefault(u.getId(), List.of()));
            uTxns.sort((a, b) -> Long.compare(
                    b.getId() != null ? b.getId() : 0L,
                    a.getId() != null ? a.getId() : 0L));
            double userCredited = 0.0;
            double userSpent = 0.0;
            List<Map<String, Object>> txnDtos = new ArrayList<>();
            for (PyWalletTransactionEntity t : uTxns) {
                if ("CREDIT".equalsIgnoreCase(t.getType())) {
                    userCredited += t.getAmount() != null ? t.getAmount() : 0.0;
                } else {
                    userSpent += t.getAmount() != null ? t.getAmount() : 0.0;
                }
                if (txnDtos.size() < 15) {
                    Map<String, Object> tm = new LinkedHashMap<>();
                    tm.put("id", t.getId());
                    tm.put("title", t.getTitle());
                    tm.put("type", t.getType());
                    tm.put("amount", t.getAmount());
                    tm.put("utr", t.getReferenceId());
                    tm.put("assignedIp", t.getAssignedIp());
                    tm.put("date", t.getCreatedAt() != null ? t.getCreatedAt().format(FMT) : "");
                    txnDtos.add(tm);
                }
            }
            if (!isOwnerUser) {
                totalCreditedAll += userCredited;
            }

            List<PyWalletRechargeRequestEntity> uReqs = reqsByUser.getOrDefault(u.getId(), List.of());
            int uPendingCount = 0;
            double uPendingAmt = 0.0;
            List<Map<String, Object>> reqDtos = new ArrayList<>();
            for (PyWalletRechargeRequestEntity r : uReqs) {
                if ("PENDING".equalsIgnoreCase(r.getStatus())) {
                    uPendingCount++;
                    uPendingAmt += r.getAmount() != null ? r.getAmount() : 0.0;
                }
                if (reqDtos.size() < 10) {
                    Map<String, Object> rm = new LinkedHashMap<>();
                    rm.put("id", r.getId());
                    rm.put("amount", r.getAmount());
                    rm.put("utr", r.getUtr());
                    rm.put("status", r.getStatus());
                    rm.put("date", r.getCreatedAt() != null ? r.getCreatedAt().format(FMT) : "");
                    reqDtos.add(rm);
                }
            }

            PySubscription sub = latestSubByUser.get(u.getId());
            String subStatus = "NONE";
            long daysLeft = 0;
            String subEnd = "";
            String planName = isOwnerUser ? "Owner Unlimited" : "5-Day Free Trial";
            String subPayStatus = isOwnerUser ? "OWNER_EXEMPT" : "NO_PAYMENT_REQUIRED";
            boolean subIsTrial = !isOwnerUser;
            boolean subIsLegacy = false;
            int cycleDay = 1;
            int totalCycleDays = isOwnerUser ? 30 : 5;
            if (isOwnerUser) {
                subStatus = "OWNER_UNLIMITED";
                daysLeft = 9999;
                subEnd = "Lifetime";
            } else if (subscriptionLifecycleService != null) {
                try {
                    Map<String, Object> subSnap = subscriptionLifecycleService.evaluateAndGetStatus(u);
                    subStatus = String.valueOf(subSnap.getOrDefault("status", "TRIAL"));
                    daysLeft = ((Number) subSnap.getOrDefault("daysRemaining", 0L)).longValue();
                    subEnd = String.valueOf(subSnap.getOrDefault("endDateFormatted", ""));
                    planName = String.valueOf(subSnap.getOrDefault("planName", "5-Day Free Trial"));
                    subPayStatus = String.valueOf(subSnap.getOrDefault("paymentStatus", "NO_PAYMENT_REQUIRED"));
                    subIsTrial = Boolean.TRUE.equals(subSnap.get("isTrial"));
                    subIsLegacy = Boolean.TRUE.equals(subSnap.get("isLegacyUser"));
                    cycleDay = ((Number) subSnap.getOrDefault("cycleDay", 1)).intValue();
                    totalCycleDays = ((Number) subSnap.getOrDefault("totalCycleDays", 5)).intValue();
                } catch (Exception ignored) {}
            } else if (sub != null) {
                subStatus = sub.getStatus() != null ? sub.getStatus().name() : "NONE";
                if (sub.getEndDate() != null) {
                    subEnd = sub.getEndDate().format(FMT);
                    daysLeft = Math.max(0, Duration.between(now, sub.getEndDate()).toDays());
                    if (sub.getEndDate().isBefore(now) && !"EXPIRED".equals(subStatus)) {
                        subStatus = "EXPIRED";
                    }
                }
            }

            Map<String, Object> row = new LinkedHashMap<>();
            row.put("userId", u.getId());
            row.put("pyCode", "PY-" + u.getId());
            row.put("fullName", u.getFullName());
            row.put("phoneNumber", u.getPhoneNumber());
            row.put("email", u.getEmail());
            row.put("role", u.getRole() != null ? u.getRole().name() : "USER");
            row.put("isOwner", isOwnerUser);
            row.put("isActive", Boolean.TRUE.equals(u.getIsActive()));
            row.put("isPhoneVerified", Boolean.TRUE.equals(u.getIsPhoneVerified()));
            row.put("joinedDate", u.getCreatedAt() != null ? u.getCreatedAt().format(FMT) : "");
            row.put("walletBalance", u.getWalletBalance());
            row.put("availableSlots", walletService.calculateAvailableSlots(u));
            row.put("totalCredited", userCredited);
            row.put("totalSpent", userSpent);
            row.put("pendingUtrCount", uPendingCount);
            row.put("pendingUtrAmount", uPendingAmt);
            row.put("subscriptionStatus", subStatus);
            row.put("planName", planName);
            row.put("isTrial", subIsTrial);
            row.put("isLegacyUser", subIsLegacy);
            row.put("paymentStatus", subPayStatus);
            row.put("cycleDay", cycleDay);
            row.put("totalCycleDays", totalCycleDays);
            row.put("daysRemaining", daysLeft);
            row.put("subscriptionEndDate", subEnd);
            row.put("dematCount", accDtos.size());
            row.put("assignedIps", new ArrayList<>(uniqueIps));
            row.put("accounts", accDtos);
            row.put("transactions", txnDtos);
            row.put("rechargeRequests", reqDtos);
            clientRows.add(row);
        }

        List<String> poolIps = ipConfigService != null ? ipConfigService.getAllIpAddresses() : List.of();
        int poolSize = poolIps.size();

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("totalClients", totalClients);
        summary.put("activeClients", activeClients);
        summary.put("blockedClients", blockedClients);
        summary.put("totalWalletLiquidity", totalWalletLiquidity);
        summary.put("totalPaidCredited", totalCreditedAll);
        summary.put("pendingUtrCount", totalPendingUtrCount);
        summary.put("pendingUtrAmount", totalPendingUtrAmount);
        summary.put("totalDematsConnected", totalDemats);
        summary.put("dematsWithStaticIp", dematsWithIp);
        summary.put("dematsWithoutIp", dematsWithoutIp);
        summary.put("poolTotalIps", poolSize);
        summary.put("poolIps", poolIps);

        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("summary", summary);
        payload.put("clients", clientRows);
        return ResponseEntity.ok(ApiResponse.success("Owner clients control overview", payload));
    }

    @PostMapping("/clients/{userId}/access")
    @Transactional
    @Operation(summary = "Owner: Enable or Block a Client Login & Live API Access")
    public ResponseEntity<?> updateClientAccess(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        if (walletService.isOwnerExempt(target)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Cannot block Platform Owner account"));
        }
        boolean active = body != null && Boolean.TRUE.equals(body.get("active"));
        target.setIsActive(active);
        pyUserRepository.save(target);
        return ResponseEntity.ok(ApiResponse.success(
                active ? ("Access enabled for " + target.getFullName()) : ("Access blocked for " + target.getFullName()),
                Map.of("userId", userId, "isActive", active)));
    }

    @PostMapping("/clients/{userId}/role")
    @Transactional
    @Operation(summary = "Owner: Promote or Demote Client Role (USER / ADMIN)")
    public ResponseEntity<?> updateClientRole(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        if (walletService.isOwnerExempt(target)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Cannot change Owner role"));
        }
        String roleStr = body != null && body.get("role") != null ? body.get("role").toString().trim().toUpperCase() : "USER";
        PyUser.Role newRole = "ADMIN".equals(roleStr) ? PyUser.Role.ADMIN : PyUser.Role.USER;
        target.setRole(newRole);
        pyUserRepository.save(target);
        return ResponseEntity.ok(ApiResponse.success(
                "Updated role of " + target.getFullName() + " to " + newRole.name(),
                Map.of("userId", userId, "role", newRole.name())));
    }

    @PostMapping("/clients/{userId}/subscription")
    @Transactional
    @Operation(summary = "Owner: Grant or Extend Client Subscription Days")
    public ResponseEntity<?> grantClientSubscription(
            @PathVariable Long userId,
            @RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        int days = 30;
        if (body != null && body.get("days") instanceof Number n) {
            days = Math.max(1, Math.min(3650, n.intValue()));
        }
        LocalDateTime now = LocalDateTime.now();
        PySubscription.Type subType = target.getRole() == PyUser.Role.ADMIN
                ? PySubscription.Type.ADMIN
                : PySubscription.Type.CLIENT;
        Optional<PySubscription> existingOpt = pySubscriptionRepository
                .findTopByPyUserAndTypeOrderByCreatedAtDesc(target, subType);
        PySubscription sub = existingOpt.orElseGet(PySubscription::new);
        sub.setPyUser(target);
        sub.setType(subType);
        sub.setIsTrial(false);
        sub.setStatus(PySubscription.Status.ACTIVE);
        sub.setPlanName("Panchayagnam " + days + "-Day Pro");
        sub.setPaymentStatus("PAID");
        sub.setPaymentMethod("OWNER_GRANTED");
        LocalDateTime base = (sub.getEndDate() != null && sub.getEndDate().isAfter(now)) ? sub.getEndDate() : now;
        if (sub.getStartDate() == null || sub.getEndDate() == null || !sub.getEndDate().isAfter(now)) {
            sub.setStartDate(now);
            base = now;
        }
        sub.setEndDate(base.toLocalDate().plusDays(Math.max(1, days - 1)).atStartOfDay());
        sub.setPlanMonths(Math.max(1, days / 30));
        pySubscriptionRepository.save(sub);

        int reactivated = subscriptionLifecycleService != null
                ? subscriptionLifecycleService.reactivateEligibleDematAccounts(target)
                : 0;

        return ResponseEntity.ok(ApiResponse.success(
                "Granted +" + days + " subscription days to " + target.getFullName()
                        + (reactivated > 0 ? " & reactivated " + reactivated + " Demat account(s)" : ""),
                Map.of("userId", userId, "status", "ACTIVE", "endDate", sub.getEndDate().format(FMT), "reactivatedAccountsCount", reactivated)));
    }

    @PostMapping("/clients/{userId}/broker-accounts/{accountId}/toggle")
    @Transactional
    @Operation(summary = "Owner: Enable or Pause a Client's Demat Account")
    public ResponseEntity<?> toggleClientBrokerAccount(
            @PathVariable Long userId,
            @PathVariable Long accountId,
            @RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyBrokerAccountEntity acc = pyBrokerAccountRepository.findById(accountId)
                .orElseThrow(() -> new IllegalArgumentException("Broker account not found: " + accountId));
        if (acc.getPyUser() == null || !Objects.equals(acc.getPyUser().getId(), userId)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Broker account does not belong to user PY-" + userId));
        }
        boolean active = body != null && Boolean.TRUE.equals(body.get("active"));
        acc.setActive(active);
        if (active) {
            acc.setPausedBySubscription(false);
        }
        pyBrokerAccountRepository.save(acc);
        return ResponseEntity.ok(ApiResponse.success(
                "Account " + acc.getClientId() + " set to " + (active ? "ACTIVE" : "PAUSED"),
                Map.of("accountId", accountId, "active", active)));
    }

    @PostMapping("/clients/create")
    @Transactional
    @Operation(summary = "Owner: Add a New Client Directly")
    public ResponseEntity<?> createClientByOwner(@RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        String fullName = body != null && body.get("fullName") != null ? body.get("fullName").toString().trim() : "";
        String phone = body != null && body.get("phoneNumber") != null ? body.get("phoneNumber").toString().trim() : "";
        String email = body != null && body.get("email") != null ? body.get("email").toString().trim() : "";
        String mpin = body != null && body.get("mpin") != null ? body.get("mpin").toString().trim() : "";
        String roleStr = body != null && body.get("role") != null ? body.get("role").toString().trim().toUpperCase() : "USER";

        if (fullName.isEmpty() || phone.length() < 10) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Full name and valid 10-digit phone number are required"));
        }
        if (mpin.length() < 4) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "4-digit MPIN is required"));
        }
        if (email.isEmpty()) {
            email = phone.replaceAll("\\D", "") + "@panchayagnam.client";
        }
        if (pyUserRepository.existsByPhoneNumber(phone)) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiResponse.error(409, "Phone number already registered: " + phone));
        }
        if (pyUserRepository.existsByEmail(email)) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(ApiResponse.error(409, "Email already registered: " + email));
        }

        PyUser newUser = new PyUser();
        newUser.setFullName(fullName);
        newUser.setPhoneNumber(phone);
        newUser.setEmail(email);
        newUser.setMpin(passwordEncoder != null ? passwordEncoder.encode(mpin) : new BCryptPasswordEncoder().encode(mpin));
        newUser.setIsPhoneVerified(true);
        newUser.setIsActive(true);
        newUser.setRole("ADMIN".equals(roleStr) ? PyUser.Role.ADMIN : PyUser.Role.USER);
        newUser.setWalletBalance(0.0);
        PyUser saved = pyUserRepository.save(newUser);

        double initialWallet = (body != null && body.get("initialWallet") instanceof Number n) ? n.doubleValue() : 0.0;
        if (initialWallet > 0 && initialWallet <= 500000) {
            walletService.directCreditUser(saved, initialWallet, "Owner Setup Credit", "OWNER_ADDED");
        }

        int subDays = (body != null && body.get("subscriptionDays") instanceof Number d) ? d.intValue() : 30;
        if (subDays > 0) {
            LocalDateTime now = LocalDateTime.now();
            PySubscription sub = new PySubscription();
            sub.setPyUser(saved);
            sub.setType(saved.getRole() == PyUser.Role.ADMIN ? PySubscription.Type.ADMIN : PySubscription.Type.CLIENT);
            sub.setIsTrial(false);
            sub.setStatus(PySubscription.Status.ACTIVE);
            sub.setStartDate(now);
            sub.setEndDate(now.plusDays(Math.min(3650, subDays)));
            sub.setPlanMonths(Math.max(1, subDays / 30));
            pySubscriptionRepository.save(sub);
        }

        return ResponseEntity.ok(ApiResponse.success(
                "Client " + saved.getFullName() + " (PY-" + saved.getId() + ") added successfully",
                Map.of("userId", saved.getId(), "pyCode", "PY-" + saved.getId())));
    }

    @DeleteMapping("/clients/{userId}")
    @Transactional
    @Operation(summary = "Owner: Remove Client & Free Connected Demat / Static IP Slots")
    public ResponseEntity<?> deleteClientByOwner(@PathVariable Long userId) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyUser target = pyUserRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("Client not found: " + userId));
        if (walletService.isOwnerExempt(target)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Cannot remove Platform Owner account"));
        }

        List<PyBrokerAccountEntity> accounts = pyBrokerAccountRepository.findByPyUserId(userId);
        if (!accounts.isEmpty()) {
            pyBrokerAccountRepository.deleteAll(accounts);
        }
        if (childAccountRepository != null) {
            var childRows = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(userId);
            if (!childRows.isEmpty()) {
                childAccountRepository.deleteAll(childRows);
            }
        }
        entityManager.createQuery("DELETE FROM PySubscription s WHERE s.pyUser.id = :uid").setParameter("uid", userId).executeUpdate();
        entityManager.createQuery("DELETE FROM PyRoleUpgradeRequest r WHERE r.pyUser.id = :uid").setParameter("uid", userId).executeUpdate();
        entityManager.createQuery("DELETE FROM PyWalletRechargeRequestEntity w WHERE w.pyUserId = :uid").setParameter("uid", userId).executeUpdate();
        entityManager.createQuery("DELETE FROM PyWalletTransactionEntity wt WHERE wt.pyUserId = :uid").setParameter("uid", userId).executeUpdate();

        pyUserRepository.delete(target);
        return ResponseEntity.ok(ApiResponse.success(
                "Removed client " + target.getFullName() + " (PY-" + userId + ") and freed all connected Demats/IPs",
                Map.of("userId", userId)));
    }

    @DeleteMapping("/clients/{userId}/broker-accounts/{accountId}")
    @Transactional
    @Operation(summary = "Owner: Remove a Client's Demat Account & Free Static IP")
    public ResponseEntity<?> deleteClientBrokerAccount(
            @PathVariable Long userId,
            @PathVariable Long accountId) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyBrokerAccountEntity acc = pyBrokerAccountRepository.findById(accountId)
                .orElseThrow(() -> new IllegalArgumentException("Broker account not found: " + accountId));
        if (acc.getPyUser() == null || !Objects.equals(acc.getPyUser().getId(), userId)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Broker account does not belong to user PY-" + userId));
        }
        String cid = acc.getClientId();
        if (ipConfigService != null) {
            ipConfigService.releaseAllocationForConnection(acc.getBrokerType(), cid);
        }
        pyBrokerAccountRepository.delete(acc);
        if (childAccountRepository != null && cid != null) {
            childAccountRepository.findByPyUserIdAndClientId(userId, cid.trim())
                    .ifPresent(childAccountRepository::delete);
        }
        return ResponseEntity.ok(ApiResponse.success(
                "Removed Demat " + cid + " and released its Static IP slot",
                Map.of("accountId", accountId, "clientId", cid)));
    }

    @PostMapping("/clients/{userId}/broker-accounts/{accountId}/ip")
    @Transactional
    @Operation(summary = "Owner: Assign, Change, or Strip Static IP on a Client's Demat Account")
    public ResponseEntity<?> updateClientBrokerAccountIp(
            @PathVariable Long userId,
            @PathVariable Long accountId,
            @RequestBody Map<String, Object> body) {
        if (!isOwnerAuthorized()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(ApiResponse.error(403, "Owner access required"));
        }
        PyBrokerAccountEntity acc = pyBrokerAccountRepository.findById(accountId)
                .orElseThrow(() -> new IllegalArgumentException("Broker account not found: " + accountId));
        if (acc.getPyUser() == null || !Objects.equals(acc.getPyUser().getId(), userId)) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Broker account does not belong to user PY-" + userId));
        }
        String rawIp = body != null && body.get("ip") != null ? body.get("ip").toString().trim() : "";
        String resolvedFormattedIp = null;
        if (rawIp.isEmpty() || "WITHOUT_IP".equalsIgnoreCase(rawIp) || "NONE".equalsIgnoreCase(rawIp)) {
            resolvedFormattedIp = null;
            if (ipConfigService != null) {
                ipConfigService.releaseAllocationForConnection(acc.getBrokerType(), acc.getClientId());
            }
        } else if ("AUTO".equalsIgnoreCase(rawIp) && ipConfigService != null) {
            var outcome = ipConfigService.allocateOrReuseForConnection(
                    acc.getBrokerType(), acc.getClientId(), acc.getId(), "AUTO", false);
            PyBrokerIpConfigEntity next = outcome.ipConfig();
            String effectiveIp = (next.getVerifiedExitIp() != null && !next.getVerifiedExitIp().isBlank())
                    ? next.getVerifiedExitIp().trim()
                    : next.getIpAddress();
            resolvedFormattedIp = effectiveIp + ":" + (next.getPortNo() != null ? next.getPortNo() : 8082);
        } else {
            String clean = rawIp.split(":")[0].trim();
            if (ipConfigService != null) {
                var check = ipConfigService.validateIpForAccount(clean, acc.getBrokerType(), acc.getClientId());
                if (!"SUCCESS".equals(check.getStatus())) {
                    return ResponseEntity.status(check.getStatusCode()).body(check);
                }
                var outcome = ipConfigService.allocateOrReuseForConnection(
                        acc.getBrokerType(), acc.getClientId(), acc.getId(), clean, false);
                PyBrokerIpConfigEntity chosen = outcome.ipConfig();
                String effectiveIp = (chosen.getVerifiedExitIp() != null && !chosen.getVerifiedExitIp().isBlank())
                        ? chosen.getVerifiedExitIp().trim()
                        : chosen.getIpAddress();
                resolvedFormattedIp = effectiveIp + ":" + (chosen.getPortNo() != null ? chosen.getPortNo() : 8082);
            } else {
                resolvedFormattedIp = clean + ":8082";
            }
        }
        acc.setBrokerRegisteredIp(resolvedFormattedIp);
        pyBrokerAccountRepository.save(acc);

        if (childAccountRepository != null && acc.getClientId() != null) {
            final String shortIp = resolvedFormattedIp != null ? resolvedFormattedIp.split(":")[0] : null;
            childAccountRepository.findByPyUserIdAndClientId(userId, acc.getClientId().trim())
                    .ifPresent(c -> {
                        c.setStaticIp(shortIp);
                        childAccountRepository.save(c);
                    });
        }

        return ResponseEntity.ok(ApiResponse.success(
                resolvedFormattedIp != null
                        ? ("Updated Static IP for " + acc.getClientId() + " to " + resolvedFormattedIp.split(":")[0])
                        : ("Removed Static IP from " + acc.getClientId() + " (Without IP)"),
                Map.of("accountId", accountId, "ip", resolvedFormattedIp != null ? resolvedFormattedIp.split(":")[0] : "")));
    }
}
