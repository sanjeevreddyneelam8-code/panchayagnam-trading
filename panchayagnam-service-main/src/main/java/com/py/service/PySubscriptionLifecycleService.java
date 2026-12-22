package com.py.service;

import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyCopyTradingChildAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyCopyTradingChildAccountRepository;
import com.py.entity.PySubscription;
import com.py.entity.PySubscriptionPaymentEntity;
import com.py.entity.PyUser;
import com.py.repo.PySubscriptionPaymentRepository;
import com.py.repo.PySubscriptionRepository;
import com.py.repo.PyUserRepository;
import com.py.wallet.entity.PyWalletTransactionEntity;
import com.py.wallet.repository.PyWalletTransactionRepository;
import com.py.wallet.service.PyWalletService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.*;

@Service
public class PySubscriptionLifecycleService {

    private static final Logger log = LoggerFactory.getLogger(PySubscriptionLifecycleService.class);

    /**
     * Users registered BEFORE 2026-12-09 10:30 AM IST (05:00:00 UTC) are grandfathered
     * with existing behavior; the 5-day free trial & 30-day expiry/auto-pause rule applies
     * to all users registering from this cutoff onwards.
     */
    public static final Instant NEW_RULE_EFFECTIVE_INSTANT = Instant.parse("2026-12-09T05:00:00Z");

    public static final int FREE_TRIAL_DAYS = 5;
    public static final int FREE_TRIAL_MAX_DEMATS = 2;
    public static final int PAID_CYCLE_DAYS = 30;
    public static final double DEFAULT_MONTHLY_FEE = 500.0;

    public static final String MSG_TRIAL_DAY_4 =
            "Your free trial is ending tomorrow. Please renew your subscription to continue using Panchayagnam without interruption.";
    public static final String MSG_TRIAL_EXPIRED =
            "Your 5-day free trial has expired. Please renew your subscription to continue trading on Panchayagnam.";
    public static final String MSG_PAID_DAY_29 =
            "Your Panchayagnam subscription expires tomorrow. Please renew your plan to avoid interruption.";
    public static final String MSG_PAID_EXPIRED =
            "Your Panchayagnam subscription has expired. All associated Demat trading accounts have been paused. Please renew to reactivate.";

    private static final DateTimeFormatter DATE_FMT = DateTimeFormatter.ofPattern("dd MMM yyyy");
    private static final DateTimeFormatter DATETIME_FMT = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");

    @Autowired
    private PySubscriptionRepository subscriptionRepository;

    @Autowired
    private PySubscriptionPaymentRepository paymentRepository;

    @Autowired
    private PyUserRepository userRepository;

    @Autowired
    private PyBrokerAccountRepository brokerAccountRepository;

    @Autowired(required = false)
    private PyCopyTradingChildAccountRepository childAccountRepository;

    @Autowired(required = false)
    private PyWalletService walletService;

    @Autowired(required = false)
    private PyWalletTransactionRepository walletTransactionRepository;

    public boolean isOwnerExempt(PyUser user) {
        return walletService != null && walletService.isOwnerExempt(user);
    }

    /**
     * Old users created before the rollout cutoff keep legacy behavior unless they enroll in the new 30-day Pro plan.
     */
    public boolean isLegacyGrandfatheredUser(PyUser user) {
        if (user == null || isOwnerExempt(user)) return false;
        if (user.getCreatedAt() == null) return true;
        Instant createdUtc = user.getCreatedAt().atZone(ZoneId.systemDefault()).toInstant();
        if (!createdUtc.isBefore(NEW_RULE_EFFECTIVE_INSTANT)) {
            return false;
        }
        PySubscription latest = findLatestSubscription(user);
        if (latest != null && !Boolean.TRUE.equals(latest.getIsTrial())
                && latest.getPlanName() != null && latest.getPlanName().contains("30-Day")) {
            return false;
        }
        return true;
    }

    private PySubscription.Type resolveSubType(PyUser user) {
        if (user == null || user.getRole() == null) return PySubscription.Type.CLIENT;
        return switch (user.getRole()) {
            case ADMIN -> PySubscription.Type.ADMIN;
            case SUPER_ADMIN -> PySubscription.Type.ADMIN;
            default -> PySubscription.Type.CLIENT;
        };
    }

    private PySubscription findLatestSubscription(PyUser user) {
        if (user == null) return null;
        PySubscription.Type preferred = resolveSubType(user);
        Optional<PySubscription> opt = subscriptionRepository.findTopByPyUserAndTypeOrderByCreatedAtDesc(user, preferred);
        if (opt.isPresent()) return opt.get();
        if (preferred != PySubscription.Type.CLIENT) {
            return subscriptionRepository.findTopByPyUserAndTypeOrderByCreatedAtDesc(user, PySubscription.Type.CLIENT).orElse(null);
        }
        return null;
    }

    /**
     * Ensures every registered non-owner client starts a 5-day free trial (max 2 Demat accounts, no payment required).
     */
    @Transactional
    public PySubscription ensureTrialOnRegistrationOrFetch(PyUser user) {
        PySubscription existing = findLatestSubscription(user);
        if (existing != null) {
            // Normalize legacy 1-month trial records strictly to the 5-day rule
            if (Boolean.TRUE.equals(existing.getIsTrial()) && existing.getStartDate() != null && existing.getEndDate() != null) {
                long spanDays = ChronoUnit.DAYS.between(existing.getStartDate().toLocalDate(), existing.getEndDate().toLocalDate());
                if (spanDays > 5) {
                    existing.setEndDate(existing.getStartDate().toLocalDate().plusDays(FREE_TRIAL_DAYS - 1L).atStartOfDay());
                    existing.setNoOfClients(FREE_TRIAL_MAX_DEMATS);
                    if (existing.getPlanName() == null || existing.getPlanName().isBlank()) {
                        existing.setPlanName("5-Day Free Trial");
                    }
                    if (existing.getPaymentStatus() == null || existing.getPaymentStatus().isBlank()) {
                        existing.setPaymentStatus("NO_PAYMENT_REQUIRED");
                    }
                    existing = subscriptionRepository.save(existing);
                }
            }
            return existing;
        }

        LocalDateTime start = user.getCreatedAt() != null ? user.getCreatedAt() : LocalDateTime.now();
        PySubscription trial = new PySubscription();
        trial.setPyUser(user);
        trial.setType(PySubscription.Type.CLIENT);
        trial.setIsTrial(true);
        trial.setStatus(PySubscription.Status.TRIAL);
        trial.setPlanName("5-Day Free Trial");
        trial.setPaymentStatus("NO_PAYMENT_REQUIRED");
        trial.setPaidAmount(0.0);
        trial.setNoOfClients(FREE_TRIAL_MAX_DEMATS);
        trial.setStartDate(start);
        trial.setEndDate(start.toLocalDate().plusDays(FREE_TRIAL_DAYS - 1L).atStartOfDay());
        return subscriptionRepository.save(trial);
    }

    /**
     * Evaluates current subscription state, transitions expired plans cleanly, and pauses associated Demat accounts
     * automatically upon Day 30 Paid Subscription expiry.
     */
    @Transactional
    public Map<String, Object> evaluateAndGetStatus(PyUser user) {
        if (user == null) {
            throw new IllegalArgumentException("User is required");
        }

        List<PyBrokerAccountEntity> demats = brokerAccountRepository.findByPyUserId(user.getId());
        long totalDemats = demats.size();
        long activeDemats = demats.stream().filter(a -> Boolean.TRUE.equals(a.getActive())).count();
        long pausedDemats = demats.stream().filter(a -> !Boolean.TRUE.equals(a.getActive())).count();

        if (isOwnerExempt(user)) {
            Map<String, Object> ownerMap = new LinkedHashMap<>();
            ownerMap.put("userId", user.getId());
            ownerMap.put("fullName", user.getFullName());
            ownerMap.put("phoneNumber", user.getPhoneNumber());
            ownerMap.put("planName", "Platform Owner Unlimited");
            ownerMap.put("type", "ADMIN");
            ownerMap.put("status", "ACTIVE");
            ownerMap.put("isTrial", false);
            ownerMap.put("paymentStatus", "OWNER_EXEMPT");
            ownerMap.put("amountPaid", 0.0);
            ownerMap.put("startDate", user.getCreatedAt() != null ? user.getCreatedAt().toString() : LocalDateTime.now().toString());
            ownerMap.put("endDate", null);
            ownerMap.put("startDateFormatted", user.getCreatedAt() != null ? user.getCreatedAt().format(DATE_FMT) : "Active");
            ownerMap.put("endDateFormatted", "Lifetime");
            ownerMap.put("cycleDay", 1);
            ownerMap.put("totalCycleDays", 30);
            ownerMap.put("daysRemaining", 9999);
            ownerMap.put("expired", false);
            ownerMap.put("tradingAllowed", true);
            ownerMap.put("maxDematAccounts", 999);
            ownerMap.put("currentDematCount", totalDemats);
            ownerMap.put("activeDematCount", activeDemats);
            ownerMap.put("pausedAccountCount", pausedDemats);
            ownerMap.put("notificationLevel", "NONE");
            ownerMap.put("notificationMessage", "");
            ownerMap.put("canRenew", false);
            ownerMap.put("isOwnerExempt", true);
            ownerMap.put("isLegacyUser", false);
            ownerMap.put("billingHistory", List.of());
            return ownerMap;
        }

        if (isLegacyGrandfatheredUser(user)) {
            PySubscription legacySub = findLatestSubscription(user);
            LocalDateTime start = legacySub != null && legacySub.getStartDate() != null
                    ? legacySub.getStartDate()
                    : (user.getCreatedAt() != null ? user.getCreatedAt() : LocalDateTime.now());
            Map<String, Object> legacyMap = new LinkedHashMap<>();
            legacyMap.put("subscriptionId", legacySub != null ? legacySub.getId() : 0L);
            legacyMap.put("userId", user.getId());
            legacyMap.put("fullName", user.getFullName());
            legacyMap.put("phoneNumber", user.getPhoneNumber());
            legacyMap.put("planName", "Standard Legacy Plan");
            legacyMap.put("type", resolveSubType(user).name());
            legacyMap.put("status", "ACTIVE");
            legacyMap.put("isTrial", false);
            legacyMap.put("paymentStatus", "LEGACY_ACTIVE");
            legacyMap.put("amountPaid", 0.0);
            legacyMap.put("monthlyFee", DEFAULT_MONTHLY_FEE);
            legacyMap.put("startDate", start.toString());
            legacyMap.put("endDate", null);
            legacyMap.put("startDateFormatted", start.toLocalDate().atStartOfDay().format(DATE_FMT));
            legacyMap.put("endDateFormatted", "Legacy Standard");
            legacyMap.put("cycleDay", 1);
            legacyMap.put("totalCycleDays", 30);
            legacyMap.put("daysRemaining", 30L);
            legacyMap.put("expired", false);
            legacyMap.put("tradingAllowed", true);
            legacyMap.put("maxDematAccounts", 999);
            legacyMap.put("currentDematCount", totalDemats);
            legacyMap.put("activeDematCount", activeDemats);
            legacyMap.put("pausedAccountCount", pausedDemats);
            legacyMap.put("notificationLevel", "NONE");
            legacyMap.put("notificationMessage", "");
            legacyMap.put("canRenew", true);
            legacyMap.put("isOwnerExempt", false);
            legacyMap.put("isLegacyUser", true);
            legacyMap.put("billingHistory", List.of());
            return legacyMap;
        }

        PySubscription sub = ensureTrialOnRegistrationOrFetch(user);
        boolean isTrial = Boolean.TRUE.equals(sub.getIsTrial());
        int subMonths = (!isTrial && sub.getPlanMonths() != null && sub.getPlanMonths() > 0) ? sub.getPlanMonths() : 1;
        int totalCycleDays = isTrial ? FREE_TRIAL_DAYS : (subMonths * PAID_CYCLE_DAYS);

        LocalDate today = LocalDate.now();
        LocalDate startDay = sub.getStartDate() != null ? sub.getStartDate().toLocalDate() : today;
        LocalDate endDay = sub.getEndDate() != null
                ? sub.getEndDate().toLocalDate()
                : startDay.plusDays(totalCycleDays - 1L);

        long elapsedDays = Math.max(0L, ChronoUnit.DAYS.between(startDay, today));
        int cycleDay = (int) Math.min(totalCycleDays, elapsedDays + 1L);
        long daysRemaining = Math.max(0L, ChronoUnit.DAYS.between(today, endDay));

        boolean reachedExpiry = !today.isBefore(endDay) || sub.getStatus() == PySubscription.Status.EXPIRED;

        if (reachedExpiry && sub.getStatus() != PySubscription.Status.EXPIRED) {
            sub.setStatus(PySubscription.Status.EXPIRED);
            subscriptionRepository.save(sub);
            if (!isTrial) {
                pauseAssociatedDematAccounts(user, endDay);
                demats = brokerAccountRepository.findByPyUserId(user.getId());
                activeDemats = demats.stream().filter(a -> Boolean.TRUE.equals(a.getActive())).count();
                pausedDemats = demats.stream().filter(a -> !Boolean.TRUE.equals(a.getActive())).count();
            }
        } else if (reachedExpiry && !isTrial) {
            // Guarantee any lingering active Demats on an already-expired paid plan are paused
            boolean anyStillActive = demats.stream().anyMatch(a -> Boolean.TRUE.equals(a.getActive()));
            if (anyStillActive) {
                pauseAssociatedDematAccounts(user, endDay);
                demats = brokerAccountRepository.findByPyUserId(user.getId());
                activeDemats = demats.stream().filter(a -> Boolean.TRUE.equals(a.getActive())).count();
                pausedDemats = demats.stream().filter(a -> !Boolean.TRUE.equals(a.getActive())).count();
            }
        }

        String notificationLevel = "NONE";
        String notificationMessage = "";
        boolean tradingAllowed = !reachedExpiry;

        if (isTrial) {
            if (reachedExpiry) {
                notificationLevel = "EXPIRED";
                notificationMessage = MSG_TRIAL_EXPIRED;
            } else if (cycleDay == 4 || daysRemaining == 1) {
                notificationLevel = "WARNING";
                notificationMessage = MSG_TRIAL_DAY_4;
            }
        } else {
            if (reachedExpiry) {
                notificationLevel = "EXPIRED";
                notificationMessage = MSG_PAID_EXPIRED;
            } else if (cycleDay == (totalCycleDays - 1) || daysRemaining == 1) {
                notificationLevel = "WARNING";
                notificationMessage = MSG_PAID_DAY_29;
            }
        }

        List<PySubscriptionPaymentEntity> payments = paymentRepository.findByPyUserIdOrderByCreatedAtDesc(user.getId());
        List<Map<String, Object>> history = new ArrayList<>();
        for (PySubscriptionPaymentEntity p : payments) {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("id", p.getId());
            row.put("planName", p.getPlanName());
            row.put("billingCycleDays", p.getBillingCycleDays());
            row.put("amount", p.getAmount());
            row.put("method", p.getMethod());
            row.put("utr", p.getUtr());
            row.put("status", p.getStatus());
            row.put("remarks", p.getAdminRemarks());
            row.put("date", p.getCreatedAt() != null ? p.getCreatedAt().format(DATETIME_FMT) : "");
            history.add(row);
        }

        // Surface latest payment status clearly (e.g., if a payment attempt FAILED or is PENDING Owner check)
        String paymentStatus = sub.getPaymentStatus();
        if (paymentStatus == null || paymentStatus.isBlank()) {
            paymentStatus = isTrial ? "NO_PAYMENT_REQUIRED" : (reachedExpiry ? "EXPIRED" : "PAID");
        }
        if (!payments.isEmpty()) {
            String latestPay = payments.get(0).getStatus();
            if ("PENDING".equalsIgnoreCase(latestPay) || "FAILED".equalsIgnoreCase(latestPay)) {
                if (reachedExpiry || isTrial) {
                    paymentStatus = latestPay;
                }
            }
        }

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("subscriptionId", sub.getId());
        out.put("userId", user.getId());
        out.put("fullName", user.getFullName());
        out.put("phoneNumber", user.getPhoneNumber());
        out.put("planName", sub.getPlanName() != null && !sub.getPlanName().isBlank()
                ? sub.getPlanName()
                : (isTrial ? "5-Day Free Trial" : "Panchayagnam 30-Day Pro"));
        out.put("type", sub.getType() != null ? sub.getType().name() : "CLIENT");
        out.put("status", sub.getStatus() != null ? sub.getStatus().name() : (reachedExpiry ? "EXPIRED" : "TRIAL"));
        out.put("isTrial", isTrial);
        out.put("paymentStatus", paymentStatus);
        out.put("amountPaid", sub.getPaidAmount() != null ? sub.getPaidAmount() : 0.0);
        out.put("monthlyFee", DEFAULT_MONTHLY_FEE);
        out.put("startDate", sub.getStartDate() != null ? sub.getStartDate().toString() : null);
        out.put("endDate", sub.getEndDate() != null ? sub.getEndDate().toString() : null);
        out.put("startDateFormatted", startDay.atStartOfDay().format(DATE_FMT));
        out.put("endDateFormatted", endDay.atStartOfDay().format(DATE_FMT));
        out.put("cycleDay", cycleDay);
        out.put("totalCycleDays", totalCycleDays);
        out.put("activeRenewalsCount", (isTrial || reachedExpiry) ? 0 : subMonths);
        out.put("daysRemaining", daysRemaining);
        out.put("expired", reachedExpiry);
        out.put("tradingAllowed", tradingAllowed);
        out.put("maxDematAccounts", isTrial ? FREE_TRIAL_MAX_DEMATS : 999);
        out.put("currentDematCount", totalDemats);
        out.put("activeDematCount", activeDemats);
        out.put("pausedAccountCount", pausedDemats);
        out.put("notificationLevel", notificationLevel);
        out.put("notificationMessage", notificationMessage);
        out.put("canRenew", true);
        out.put("isOwnerExempt", false);
        out.put("isLegacyUser", false);
        out.put("billingHistory", history);
        return out;
    }

    /**
     * Pauses all associated Demat accounts (and copy-trading child links) on Day 30 Paid Subscription expiry.
     */
    @Transactional
    public int pauseAssociatedDematAccounts(PyUser user, LocalDate expiredOn) {
        if (user == null || isOwnerExempt(user)) return 0;
        int pausedCount = 0;
        List<PyBrokerAccountEntity> accounts = brokerAccountRepository.findByPyUserId(user.getId());
        for (PyBrokerAccountEntity acc : accounts) {
            if (Boolean.TRUE.equals(acc.getActive())) {
                acc.setActive(false);
                acc.setPausedBySubscription(true);
                acc.setLastLoginError("Account paused: 30-day subscription expired on " + expiredOn.format(DATE_FMT) + ". Renew to reactivate.");
                brokerAccountRepository.save(acc);
                pausedCount++;
            }
        }
        if (childAccountRepository != null) {
            List<PyCopyTradingChildAccountEntity> children = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(user.getId());
            for (PyCopyTradingChildAccountEntity c : children) {
                if (Boolean.TRUE.equals(c.getActive())) {
                    c.setActive(false);
                    c.setPausedBySubscription(true);
                    childAccountRepository.save(c);
                }
            }
        }
        if (pausedCount > 0) {
            log.info("Auto-paused {} Demat account(s) for userId={} after 30-day subscription expiry", pausedCount, user.getId());
        }
        return pausedCount;
    }

    /**
     * Automatically reactivates ONLY eligible accounts (those paused due to subscription expiry) after successful payment.
     */
    @Transactional
    public int reactivateEligibleDematAccounts(PyUser user) {
        if (user == null) return 0;
        int reactivatedCount = 0;
        List<PyBrokerAccountEntity> accounts = brokerAccountRepository.findByPyUserId(user.getId());
        for (PyBrokerAccountEntity acc : accounts) {
            if (Boolean.TRUE.equals(acc.getPausedBySubscription())) {
                acc.setActive(true);
                acc.setPausedBySubscription(false);
                if (acc.getLastLoginError() != null && acc.getLastLoginError().startsWith("Account paused:")) {
                    acc.setLastLoginError(null);
                }
                brokerAccountRepository.save(acc);
                reactivatedCount++;
            }
        }
        if (childAccountRepository != null) {
            List<PyCopyTradingChildAccountEntity> children = childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(user.getId());
            for (PyCopyTradingChildAccountEntity c : children) {
                if (Boolean.TRUE.equals(c.getPausedBySubscription())) {
                    c.setActive(true);
                    c.setPausedBySubscription(false);
                    childAccountRepository.save(c);
                }
            }
        }
        if (reactivatedCount > 0) {
            log.info("Auto-reactivated {} eligible Demat account(s) for userId={} after subscription payment", reactivatedCount, user.getId());
        }
        return reactivatedCount;
    }

    /**
     * Checks whether adding a Demat account is allowed right now and whether the ₹500 slot wallet fee applies.
     * During Free Trial (Days 1-4): max 2 Demats per login, NO payment required.
     * If error message is non-null, adding must be rejected with that reason.
     */
    public DematAdditionDecision evaluateDematAdditionPermission(PyUser user) {
        if (user == null) {
            return new DematAdditionDecision(false, false, "Authenticated user not found");
        }
        if (isOwnerExempt(user)) {
            return new DematAdditionDecision(true, false, null);
        }
        if (isLegacyGrandfatheredUser(user)) {
            if (walletService != null && !walletService.hasSufficientBalanceForSlot(user)) {
                return new DematAdditionDecision(false, true,
                        "Insufficient wallet balance (₹" + String.format("%.2f", user.getWalletBalance())
                                + "). Please add ₹500 to your wallet to connect a Demat account and unlock a Static IP.");
            }
            return new DematAdditionDecision(true, walletService != null, null);
        }

        Map<String, Object> status = evaluateAndGetStatus(user);
        boolean expired = Boolean.TRUE.equals(status.get("expired"));
        boolean isTrial = Boolean.TRUE.equals(status.get("isTrial"));
        long existingCount = brokerAccountRepository.countByPyUser(user);

        if (expired) {
            String msg = isTrial
                    ? "Your 5-day free trial has expired. Please renew your subscription to connect or trade with Demat accounts."
                    : "Your Panchayagnam 30-day subscription has expired. Please renew your subscription to reactivate Demat accounts.";
            return new DematAdditionDecision(false, false, msg);
        }

        if (isTrial) {
            if (existingCount >= FREE_TRIAL_MAX_DEMATS) {
                return new DematAdditionDecision(false, false,
                        "Free trial limit reached: Maximum " + FREE_TRIAL_MAX_DEMATS + " Demat accounts allowed during the 5-day free trial. Renew to the 30-day Pro plan to add more.");
            }
            // No payment required during the 5-day free trial (up to 2 accounts)
            return new DematAdditionDecision(true, false, null);
        }

        // Paid 30-day subscription: up to 2 included Demat accounts free, ₹500/slot for additional Demats if needed
        if (existingCount < FREE_TRIAL_MAX_DEMATS) {
            return new DematAdditionDecision(true, false, null);
        }
        if (walletService != null && !walletService.hasSufficientBalanceForSlot(user)) {
            return new DematAdditionDecision(false, true,
                    "Insufficient wallet balance (₹" + String.format("%.2f", user.getWalletBalance())
                            + "). Please add ₹500 to your wallet to connect additional Demat slots beyond 2.");
        }
        return new DematAdditionDecision(true, true, null);
    }

    /**
     * Enforces active trial/paid subscription + active account check on trade execution endpoints.
     */
    public void assertTradingAllowedForUser(Long userId, PyBrokerAccountEntity targetAccount) {
        if (userId == null || userId <= 0) return;
        PyUser user = userRepository.findById(userId).orElse(null);
        if (user == null || isOwnerExempt(user)) return;
        if (isLegacyGrandfatheredUser(user)) {
            if (targetAccount != null && !Boolean.TRUE.equals(targetAccount.getActive())) {
                throw new IllegalStateException("Demat account " + targetAccount.getClientId() + " is currently paused.");
            }
            return;
        }

        Map<String, Object> status = evaluateAndGetStatus(user);
        if (!Boolean.TRUE.equals(status.get("tradingAllowed"))) {
            boolean isTrial = Boolean.TRUE.equals(status.get("isTrial"));
            throw new IllegalStateException(isTrial
                    ? MSG_TRIAL_EXPIRED
                    : MSG_PAID_EXPIRED);
        }
        if (targetAccount != null && !Boolean.TRUE.equals(targetAccount.getActive())) {
            throw new IllegalStateException(
                    "Demat account " + targetAccount.getClientId() + " is paused. Please activate or renew your Panchayagnam subscription to resume trading.");
        }
    }

    /**
     * Activates one or more 30-day Paid Subscription billing cycles based on payment amount
     * (₹500 = 1 active renewal / 30 days, ₹1,000 = 2 active renewals / 60 days, etc.)
     * and automatically reactivates all eligible paused Demat accounts.
     */
    @Transactional
    public Map<String, Object> activate30DaySubscriptionAfterPayment(
            PyUser user,
            double paidAmount,
            String method,
            String reference,
            String planLabel) {
        int cycles = paidAmount >= DEFAULT_MONTHLY_FEE
                ? Math.max(1, (int) Math.floor(paidAmount / DEFAULT_MONTHLY_FEE))
                : 1;
        return activateMultiCycleSubscriptionAfterPayment(user, paidAmount, cycles, method, reference, planLabel);
    }

    @Transactional
    public Map<String, Object> activateMultiCycleSubscriptionAfterPayment(
            PyUser user,
            double paidAmount,
            int explicitCycles,
            String method,
            String reference,
            String planLabel) {
        LocalDateTime now = LocalDateTime.now();
        PySubscription current = ensureTrialOnRegistrationOrFetch(user);

        int addCycles = Math.max(1, explicitCycles);
        int addDays = addCycles * PAID_CYCLE_DAYS;

        boolean extendingActivePaid = !Boolean.TRUE.equals(current.getIsTrial())
                && current.getStatus() == PySubscription.Status.ACTIVE
                && current.getEndDate() != null
                && current.getEndDate().isAfter(now);

        LocalDateTime newStart;
        LocalDateTime newEnd;
        int totalMonths;
        double cumulativePaid;
        if (extendingActivePaid) {
            newStart = current.getStartDate() != null ? current.getStartDate() : now;
            newEnd = current.getEndDate().toLocalDate().plusDays(addDays).atStartOfDay();
            int prevMonths = (current.getPlanMonths() != null && current.getPlanMonths() > 0) ? current.getPlanMonths() : 1;
            totalMonths = prevMonths + addCycles;
            double prevPaid = current.getPaidAmount() != null ? current.getPaidAmount() : 0.0;
            cumulativePaid = prevPaid + paidAmount;
        } else {
            newStart = now;
            newEnd = now.toLocalDate().plusDays((long) addDays - 1L).atStartOfDay();
            totalMonths = addCycles;
            cumulativePaid = paidAmount;
        }

        String defaultPlan = totalMonths > 1
                ? "Panchayagnam Pro (" + totalMonths + " Active Renewals · " + (totalMonths * PAID_CYCLE_DAYS) + " Days)"
                : "Panchayagnam 30-Day Pro";

        PySubscription nextSub = new PySubscription();
        nextSub.setPyUser(user);
        nextSub.setType(resolveSubType(user));
        nextSub.setIsTrial(false);
        nextSub.setStatus(PySubscription.Status.ACTIVE);
        nextSub.setPlanName(planLabel != null && !planLabel.isBlank() ? planLabel : defaultPlan);
        nextSub.setPaymentStatus("PAID");
        nextSub.setPaymentMethod(method);
        nextSub.setPaymentReference(reference);
        nextSub.setPaidAmount(cumulativePaid);
        nextSub.setPlanMonths(totalMonths);
        nextSub.setNoOfClients(Math.max(10, (int) brokerAccountRepository.countByPyUser(user)));
        nextSub.setStartDate(newStart);
        nextSub.setEndDate(newEnd);
        subscriptionRepository.save(nextSub);

        int reactivated = reactivateEligibleDematAccounts(user);
        Map<String, Object> status = evaluateAndGetStatus(user);
        status.put("reactivatedAccountsCount", reactivated);
        status.put("activatedCycles", addCycles);
        status.put("activatedDays", addDays);
        status.put("renewalResult", "ACTIVATED");
        return status;
    }

    /**
     * Automatically renews client's subscription immediately when money is credited to their wallet:
     * ₹500 -> 1 active renewal (30 days), ₹1,000 -> 2 active renewals (60 days), ₹1,500 -> 3 renewals (90 days), etc.
     * Any remainder below ₹500 stays in the wallet balance.
     */
    @Transactional
    public Map<String, Object> autoRenewAfterWalletCredit(
            PyUser user,
            double creditedAmount,
            String sourceMethod,
            String reference) {
        if (user == null || isOwnerExempt(user) || creditedAmount < DEFAULT_MONTHLY_FEE) {
            return Map.of("autoRenewed", false, "autoRenewedCycles", 0, "autoRenewedDays", 0);
        }
        int cycles = (int) Math.floor(creditedAmount / DEFAULT_MONTHLY_FEE);
        double renewFee = cycles * DEFAULT_MONTHLY_FEE;
        if (cycles <= 0 || user.getWalletBalance() < renewFee) {
            return Map.of("autoRenewed", false, "autoRenewedCycles", 0, "autoRenewedDays", 0);
        }

        double updatedBalance = user.getWalletBalance() - renewFee;
        user.setWalletBalance(updatedBalance);
        userRepository.save(user);

        int addDays = cycles * PAID_CYCLE_DAYS;
        String txnRef = "AUTORENEW-" + cycles + "X-" + System.currentTimeMillis();
        if (walletTransactionRepository != null) {
            PyWalletTransactionEntity wTxn = new PyWalletTransactionEntity();
            wTxn.setPyUserId(user.getId());
            wTxn.setTitle("Auto Subscription Renewal (" + cycles + " Active "
                    + (cycles > 1 ? "Renewals" : "Renewal") + " · " + addDays + " Days)");
            wTxn.setType("DEBIT");
            wTxn.setAmount(renewFee);
            wTxn.setBalanceAfter(updatedBalance);
            wTxn.setReferenceId(txnRef);
            walletTransactionRepository.save(wTxn);
        }

        String planLabel = cycles > 1
                ? "Panchayagnam Pro (" + cycles + " Active Renewals · " + addDays + " Days)"
                : "Panchayagnam 30-Day Pro";
        PySubscriptionPaymentEntity paid = new PySubscriptionPaymentEntity();
        paid.setPyUserId(user.getId());
        paid.setUserFullName(user.getFullName());
        paid.setUserPhone(user.getPhoneNumber());
        paid.setPlanName(planLabel);
        paid.setBillingCycleDays(addDays);
        paid.setAmount(renewFee);
        paid.setMethod("WALLET_AUTO_RENEW");
        paid.setUtr(txnRef);
        paid.setStatus("PAID");
        paid.setAdminRemarks("Auto-renewed " + cycles + " cycle(s) / " + addDays + " days from wallet top-up"
                + (reference != null && !reference.isBlank() ? " (Ref: " + reference + ")" : ""));
        paid.setReviewedAt(LocalDateTime.now());
        paymentRepository.save(paid);

        Map<String, Object> activated = activateMultiCycleSubscriptionAfterPayment(
                user, renewFee, cycles, "WALLET_AUTO_RENEW", txnRef, null);
        Map<String, Object> res = new LinkedHashMap<>();
        res.put("autoRenewed", true);
        res.put("autoRenewedCycles", cycles);
        res.put("autoRenewedDays", addDays);
        res.put("reactivatedAccountsCount", activated.getOrDefault("reactivatedAccountsCount", 0));
        res.put("subscriptionStatus", activated);
        return res;
    }

    /**
     * Records a FAILED payment without modifying expiry or reactivating any paused accounts.
     */
    @Transactional
    public Map<String, Object> recordFailedPaymentAttempt(
            PyUser user,
            double amount,
            String method,
            String reference,
            String failureReason) {
        PySubscriptionPaymentEntity failed = new PySubscriptionPaymentEntity();
        failed.setPyUserId(user.getId());
        failed.setUserFullName(user.getFullName());
        failed.setUserPhone(user.getPhoneNumber());
        failed.setPlanName("Panchayagnam 30-Day Pro");
        failed.setBillingCycleDays(PAID_CYCLE_DAYS);
        failed.setAmount(amount);
        failed.setMethod(method);
        failed.setUtr(reference);
        failed.setStatus("FAILED");
        failed.setAdminRemarks(failureReason != null && !failureReason.isBlank() ? failureReason : "Payment failed");

        PySubscription current = findLatestSubscription(user);
        if (current != null) {
            failed.setSubscriptionId(current.getId());
            current.setPaymentStatus("FAILED");
            subscriptionRepository.save(current);
        }
        paymentRepository.save(failed);

        // CRITICAL RULE: Never reactivate accounts when payment fails
        Map<String, Object> status = evaluateAndGetStatus(user);
        status.put("renewalResult", "FAILED");
        status.put("failureReason", failed.getAdminRemarks());
        return status;
    }

    @Transactional
    public Map<String, Object> renewViaWallet(PyUser user, Double requestedAmount) {
        int cycles = (requestedAmount != null && requestedAmount >= DEFAULT_MONTHLY_FEE)
                ? Math.max(1, (int) Math.floor(requestedAmount / DEFAULT_MONTHLY_FEE))
                : 1;
        double fee = cycles * DEFAULT_MONTHLY_FEE;
        int addDays = cycles * PAID_CYCLE_DAYS;
        if (!isOwnerExempt(user) && user.getWalletBalance() < fee) {
            String err = "Payment failed: Insufficient wallet balance (₹" + String.format("%.2f", user.getWalletBalance())
                    + "). Minimum ₹" + String.format("%.0f", fee) + " required for " + cycles + " renewal cycle(s) (" + addDays + " days).";
            recordFailedPaymentAttempt(user, fee, "WALLET", "WALLET_INSUFFICIENT", err);
            throw new IllegalStateException(err);
        }

        String txnRef = "SUB" + addDays + "D-" + System.currentTimeMillis();
        if (!isOwnerExempt(user)) {
            double updated = user.getWalletBalance() - fee;
            user.setWalletBalance(updated);
            userRepository.save(user);

            if (walletTransactionRepository != null) {
                PyWalletTransactionEntity wTxn = new PyWalletTransactionEntity();
                wTxn.setPyUserId(user.getId());
                wTxn.setTitle("Panchayagnam " + addDays + "-Day Subscription (" + cycles + "x Renewal)");
                wTxn.setType("DEBIT");
                wTxn.setAmount(fee);
                wTxn.setBalanceAfter(updated);
                wTxn.setReferenceId(txnRef);
                walletTransactionRepository.save(wTxn);
            }
        }

        String planLabel = cycles > 1
                ? "Panchayagnam Pro (" + cycles + " Active Renewals · " + addDays + " Days)"
                : "Panchayagnam 30-Day Pro";
        PySubscriptionPaymentEntity paid = new PySubscriptionPaymentEntity();
        paid.setPyUserId(user.getId());
        paid.setUserFullName(user.getFullName());
        paid.setUserPhone(user.getPhoneNumber());
        paid.setPlanName(planLabel);
        paid.setBillingCycleDays(addDays);
        paid.setAmount(fee);
        paid.setMethod("WALLET");
        paid.setUtr(txnRef);
        paid.setStatus("PAID");
        paid.setAdminRemarks("Instant Wallet Subscription Renewal (" + cycles + "x = " + addDays + " Days)");
        paid.setReviewedAt(LocalDateTime.now());
        paymentRepository.save(paid);

        return activateMultiCycleSubscriptionAfterPayment(user, fee, cycles, "WALLET", txnRef, null);
    }

    @Transactional
    public Map<String, Object> submitUpiRenewalRequest(PyUser user, Double requestedAmount, String method, String utr) {
        double fee = (requestedAmount != null && requestedAmount >= DEFAULT_MONTHLY_FEE) ? requestedAmount : DEFAULT_MONTHLY_FEE;
        String cleanUtr = utr == null ? "" : utr.trim();
        if (cleanUtr.length() < 8 || cleanUtr.toUpperCase().startsWith("AUTO") || cleanUtr.contains("PENDING")) {
            recordFailedPaymentAttempt(user, fee, method != null ? method : "UPI_UTR", cleanUtr, "Invalid or incomplete UPI UTR reference");
            throw new IllegalArgumentException("Please enter a valid UPI UTR / Reference Number (minimum 8 characters).");
        }
        if (paymentRepository.existsByUtrIgnoreCaseAndStatusNot(cleanUtr, "FAILED")) {
            throw new IllegalArgumentException("This UTR (" + cleanUtr + ") has already been submitted.");
        }

        PySubscription current = ensureTrialOnRegistrationOrFetch(user);

        PySubscriptionPaymentEntity req = new PySubscriptionPaymentEntity();
        req.setPyUserId(user.getId());
        req.setSubscriptionId(current.getId());
        req.setUserFullName(user.getFullName());
        req.setUserPhone(user.getPhoneNumber());
        req.setPlanName("Panchayagnam 30-Day Pro");
        req.setBillingCycleDays(PAID_CYCLE_DAYS);
        req.setAmount(fee);
        req.setMethod(method != null && !method.isBlank() ? method : "PhonePe UPI QR");
        req.setUtr(cleanUtr);
        req.setStatus("PENDING");
        req.setAdminRemarks("Awaiting Owner verification before 30-day activation");
        paymentRepository.save(req);

        current.setPaymentStatus("PENDING");
        subscriptionRepository.save(current);

        Map<String, Object> status = evaluateAndGetStatus(user);
        status.put("renewalResult", "PENDING_APPROVAL");
        status.put("pendingPaymentId", req.getId());
        return status;
    }

    @Transactional
    public Map<String, Object> approveSubscriptionPayment(Long paymentId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only Platform Owner can approve subscription payments");
        }
        PySubscriptionPaymentEntity pay = paymentRepository.findById(paymentId)
                .orElseThrow(() -> new IllegalArgumentException("Subscription payment not found: " + paymentId));
        if (!"PENDING".equalsIgnoreCase(pay.getStatus())) {
            throw new IllegalStateException("Subscription payment already " + pay.getStatus());
        }
        PyUser target = userRepository.findById(pay.getPyUserId())
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + pay.getPyUserId()));

        pay.setStatus("PAID");
        pay.setReviewedBy(owner.getId());
        pay.setReviewedAt(LocalDateTime.now());
        pay.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Approved by Owner — 30-day cycle activated");
        paymentRepository.save(pay);

        return activate30DaySubscriptionAfterPayment(
                target,
                pay.getAmount() != null ? pay.getAmount() : DEFAULT_MONTHLY_FEE,
                pay.getMethod(),
                pay.getUtr(),
                pay.getPlanName());
    }

    @Transactional
    public Map<String, Object> rejectSubscriptionPayment(Long paymentId, PyUser owner, String remarks) {
        if (!isOwnerExempt(owner)) {
            throw new SecurityException("Only Platform Owner can reject subscription payments");
        }
        PySubscriptionPaymentEntity pay = paymentRepository.findById(paymentId)
                .orElseThrow(() -> new IllegalArgumentException("Subscription payment not found: " + paymentId));
        if (!"PENDING".equalsIgnoreCase(pay.getStatus())) {
            throw new IllegalStateException("Subscription payment already " + pay.getStatus());
        }
        pay.setStatus("FAILED");
        pay.setReviewedBy(owner.getId());
        pay.setReviewedAt(LocalDateTime.now());
        pay.setAdminRemarks(remarks != null && !remarks.isBlank() ? remarks : "Payment verification failed");
        paymentRepository.save(pay);

        PyUser target = userRepository.findById(pay.getPyUserId()).orElse(null);
        if (target != null) {
            PySubscription current = findLatestSubscription(target);
            if (current != null) {
                current.setPaymentStatus("FAILED");
                subscriptionRepository.save(current);
            }
            return evaluateAndGetStatus(target);
        }
        return Map.of("status", "FAILED");
    }

    public List<Map<String, Object>> listAllSubscriptionPaymentsForAdmin() {
        List<Map<String, Object>> list = new ArrayList<>();
        for (PySubscriptionPaymentEntity p : paymentRepository.findAllByOrderByCreatedAtDesc()) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", p.getId());
            m.put("pyUserId", p.getPyUserId());
            m.put("userFullName", p.getUserFullName());
            m.put("userPhone", p.getUserPhone());
            m.put("planName", p.getPlanName());
            m.put("amount", p.getAmount());
            m.put("method", p.getMethod());
            m.put("utr", p.getUtr());
            m.put("status", p.getStatus());
            m.put("remarks", p.getAdminRemarks());
            m.put("date", p.getCreatedAt() != null ? p.getCreatedAt().format(DATETIME_FMT) : "");
            list.add(m);
        }
        return list;
    }

    /**
     * Automated lifecycle sweep: runs every 5 minutes to expire finished trials/subscriptions
     * and automatically pause all associated Demat accounts when a 30-day paid plan reaches Day 30 expiry.
     */
    @Scheduled(fixedDelay = 300000, initialDelay = 20000)
    @Transactional
    public void runSubscriptionExpirySweep() {
        try {
            List<PyUser> users = userRepository.findAll();
            for (PyUser u : users) {
                if (u == null || isOwnerExempt(u) || isLegacyGrandfatheredUser(u)) continue;
                evaluateAndGetStatus(u);
            }
        } catch (Exception e) {
            log.warn("Subscription lifecycle sweep encountered non-fatal error: {}", e.getMessage());
        }
    }

    public static class DematAdditionDecision {
        private final boolean allowed;
        private final boolean requiresWalletSlotFee;
        private final String errorMessage;

        public DematAdditionDecision(boolean allowed, boolean requiresWalletSlotFee, String errorMessage) {
            this.allowed = allowed;
            this.requiresWalletSlotFee = requiresWalletSlotFee;
            this.errorMessage = errorMessage;
        }

        public boolean isAllowed() { return allowed; }
        public boolean isRequiresWalletSlotFee() { return requiresWalletSlotFee; }
        public String getErrorMessage() { return errorMessage; }
    }
}
