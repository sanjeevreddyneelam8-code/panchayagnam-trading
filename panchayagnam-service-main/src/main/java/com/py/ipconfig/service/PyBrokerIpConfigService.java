package com.py.ipconfig.service;

import com.py.common.dto.ApiResponse;
import com.py.common.enums.BrokerType;
import com.py.demataccount.dto.AccountIpProjection;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.ipconfig.dto.ConsolidatedIpReport;
import com.py.ipconfig.dto.IpAccount;
import com.py.ipconfig.dto.IpHealthDto;
import com.py.ipconfig.dto.IpReport;
import com.py.ipconfig.entity.PyBrokerIpAllocationEntity;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.entity.PyBrokerIpCounterEntity;
import com.py.ipconfig.repository.PyBrokerIpAllocationRepository;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.ipconfig.repository.PyBrokerIpCounterRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.client.RestTemplate;

import java.time.LocalDateTime;
import java.util.*;
import java.util.stream.Collectors;

@Component
public class PyBrokerIpConfigService {

    private static final Logger log = LoggerFactory.getLogger(PyBrokerIpConfigService.class);

    public record AllocationOutcome(
            PyBrokerIpConfigEntity ipConfig,
            PyBrokerIpAllocationEntity allocation,
            boolean reused,
            long brokerCounterValue
    ) {}

    @Autowired
    private PyBrokerIpConfigRepository pyBrokerIpConfigRepository;

    @Autowired
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Autowired(required = false)
    private PyBrokerIpCounterRepository counterRepository;

    @Autowired(required = false)
    private PyBrokerIpAllocationRepository allocationRepository;

    @Autowired(required = false)
    private BrokerProxyHttpService brokerProxyHttpService;

    @Autowired
    private RestTemplate restTemplate;

    private java.util.concurrent.ExecutorService rmsExecutor;

    @Autowired(required = false)
    @Qualifier("rmsExecutor")
    public void setRmsExecutor(java.util.concurrent.ExecutorService rmsExecutor) {
        this.rmsExecutor = rmsExecutor;
    }

    @Value("${server.outbound-ip:200.97.177.140}")
    private String defaultOutboundIp;

    @Autowired(required = false)
    private com.py.demataccount.repository.PyCopyTradingChildAccountRepository childAccountRepository;

    /**
     * Explicit static IP overrides requested by the owner where API keys + TOTP
     * were already registered on a specific IP (e.g. 200.97.177.140).
     */
    private static final Map<String, String> PINNED_CLIENT_IPS = Map.of(
            "ROJS1201", "200.97.177.140",
            "S559395", "200.97.177.140"
    );

    public static String getPinnedStaticIpForClient(String clientId) {
        if (clientId == null || clientId.isBlank()) {
            return null;
        }
        return PINNED_CLIENT_IPS.get(clientId.trim().toUpperCase());
    }

    public boolean isDefaultServerIp(String ip) {
        String clean = extractIpAddress(ip);
        if (clean == null || clean.isBlank()) {
            return false;
        }
        String server = defaultOutboundIp != null && !defaultOutboundIp.isBlank()
                ? defaultOutboundIp.trim()
                : IpPoolSanitizerRunner.PRIMARY_MULTI_BROKER_IP;
        return clean.equals(server) || clean.equals(IpPoolSanitizerRunner.PRIMARY_MULTI_BROKER_IP);
    }

    public String extractIpAddress(String ipWithPort) {
        if (ipWithPort == null || ipWithPort.isEmpty()) {
            return ipWithPort;
        }
        int firstColon = ipWithPort.indexOf(':');
        int lastColon = ipWithPort.lastIndexOf(':');
        if (firstColon == -1) return ipWithPort;
        if (firstColon == lastColon) {
            return ipWithPort.substring(0, firstColon);
        }
        return ipWithPort;
    }

    public Integer extractPortNumber(String ipWithPort) {
        if (ipWithPort == null || ipWithPort.isEmpty()) return null;
        int firstColon = ipWithPort.indexOf(':');
        int lastColon = ipWithPort.lastIndexOf(':');
        if (firstColon == -1 || firstColon != lastColon) return null;
        String portStr = ipWithPort.substring(firstColon + 1);
        try {
            return Integer.valueOf(portStr);
        } catch (NumberFormatException ex) {
            return null;
        }
    }

    public PyBrokerIpConfigEntity getIpConfigOrThrow(String ipAddress) {
        return pyBrokerIpConfigRepository
                .findByIpAddress(extractIpAddress(ipAddress))
                .orElseThrow(() -> new RuntimeException("IP not found in DB: " + ipAddress));
    }

    private String normalizeConnectionKey(BrokerType brokerType, String connectionKey) {
        String key = connectionKey == null ? "" : connectionKey.trim().toUpperCase();
        return key;
    }

    private String effectiveExitIp(PyBrokerIpConfigEntity cfg) {
        if (cfg == null) return "";
        if (cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()) {
            return extractIpAddress(cfg.getVerifiedExitIp().trim());
        }
        return cfg.getIpAddress() != null ? extractIpAddress(cfg.getIpAddress().trim()) : "";
    }

    private String effectiveExitIp(PyBrokerIpAllocationEntity alloc) {
        if (alloc == null) return "";
        if (alloc.getVerifiedExitIp() != null && !alloc.getVerifiedExitIp().isBlank()) {
            return extractIpAddress(alloc.getVerifiedExitIp().trim());
        }
        return alloc.getProxyIp() != null ? extractIpAddress(alloc.getProxyIp().trim()) : "";
    }

    /**
     * Resolves the single broker-facing whitelist/exit IP to show clients.
     * Hides NAT proxy ingress IP (e.g. 62.93.164.201) when verifiedExitIp (e.g. 151.247.89.232) is known.
     */
    public String resolveWhitelistIpForDisplay(String rawIpOrHostPort) {
        if (rawIpOrHostPort == null || rawIpOrHostPort.isBlank()) {
            return "";
        }
        String norm = extractIpAddress(rawIpOrHostPort.trim());
        if (pyBrokerIpConfigRepository != null) {
            Optional<PyBrokerIpConfigEntity> byExitOpt = pyBrokerIpConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(norm);
            if (byExitOpt.isPresent()) {
                return norm;
            }
            List<PyBrokerIpConfigEntity> byIp = pyBrokerIpConfigRepository.findAllByIpAddressOrderByIdAsc(norm);
            if (byIp.size() == 1) {
                String exit = effectiveExitIp(byIp.get(0));
                if (!exit.isBlank()) {
                    return exit;
                }
            }
        }
        return norm;
    }

    private boolean isExclusiveRequired(PyBrokerIpConfigEntity cfg) {
        if (cfg == null) return true;
        if (cfg.getExclusiveIp() != null) {
            return cfg.getExclusiveIp();
        }
        // Every pool IP (including the server IP 200.97.177.140 and every proxy) is exclusive per broker:
        // 1 AngelOne + 1 Motilal + 1 ProfitMart + 1 Zerodha + 1 Upstox per IP.
        return true;
    }

    /**
     * Returns enabled non-fake pool entries in strict FCFS order (ID ascending), deduplicated by effective IP.
     * Includes BOTH the primary server IP (200.97.177.140) and configured proxies so every IP in the pool
     * (e.g. 1 server + 6 proxies = 7 IPs) is available across all distinct brokers (1 account per broker per IP).
     */
    public List<PyBrokerIpConfigEntity> getOrderedPoolForAllocation() {
        List<PyBrokerIpConfigEntity> all = pyBrokerIpConfigRepository.findAllByOrderByIdAsc()
                .stream()
                .filter(c -> c.getIpAddress() != null && !c.getIpAddress().isBlank())
                .filter(c -> !IpPoolSanitizerRunner.isFakeOrLoopback(c.getIpAddress()))
                .filter(c -> !Boolean.FALSE.equals(c.getEnabled()))
                .collect(Collectors.toList());

        boolean hasConfiguredProxies = all.stream()
                .anyMatch(c -> c.getProxyPort() != null && c.getProxyPort() > 0);

        Map<String, PyBrokerIpConfigEntity> dedupByEffectiveIp = new LinkedHashMap<>();
        for (PyBrokerIpConfigEntity candidate : all) {
            String exit = effectiveExitIp(candidate);
            if (exit == null || exit.isBlank()) {
                continue;
            }
            boolean isServer = isDefaultServerIp(candidate.getIpAddress()) || isDefaultServerIp(exit);
            boolean isProxy = candidate.getProxyPort() != null && candidate.getProxyPort() > 0;
            // Drop legacy unproxied non-server gateway shadow rows (e.g. unproxied 62.93.164.201) when proxies exist
            if (hasConfiguredProxies && !isServer && !isProxy
                    && IpPoolSanitizerRunner.PROFITMART_STATIC_IP.equals(extractIpAddress(candidate.getIpAddress()))) {
                continue;
            }
            String groupKey = poolGroupKey(candidate, exit);
            PyBrokerIpConfigEntity existing = dedupByEffectiveIp.get(groupKey);
            if (existing == null || scorePoolConfig(candidate) > scorePoolConfig(existing)) {
                dedupByEffectiveIp.put(groupKey, candidate);
            }
        }
        // Order: direct server IP(s) (200.97.177.140) FIRST (#1 per broker), then configured proxies (#2..#7)
        List<PyBrokerIpConfigEntity> ordered = new ArrayList<>();
        for (PyBrokerIpConfigEntity cfg : dedupByEffectiveIp.values()) {
            if (isDefaultServerIp(cfg.getIpAddress()) && (cfg.getProxyPort() == null || cfg.getProxyPort() <= 0)) {
                ordered.add(cfg);
            }
        }
        for (PyBrokerIpConfigEntity cfg : dedupByEffectiveIp.values()) {
            if (cfg.getProxyPort() != null && cfg.getProxyPort() > 0) {
                ordered.add(cfg);
            }
        }
        for (PyBrokerIpConfigEntity cfg : dedupByEffectiveIp.values()) {
            if (!isDefaultServerIp(cfg.getIpAddress()) && (cfg.getProxyPort() == null || cfg.getProxyPort() <= 0)) {
                ordered.add(cfg);
            }
        }
        return ordered;
    }

    private String poolGroupKey(PyBrokerIpConfigEntity c, String exit) {
        String base = (exit == null || exit.isBlank()) ? extractIpAddress(c.getIpAddress()) : exit;
        boolean unprobedGatewayProxy = (c.getVerifiedExitIp() == null || c.getVerifiedExitIp().isBlank())
                && c.getProxyPort() != null && c.getProxyPort() > 0
                && c.getProxyUsername() != null && !c.getProxyUsername().isBlank();
        if (unprobedGatewayProxy) {
            return base + "|u:" + c.getProxyUsername().trim();
        }
        return base;
    }

    private int scorePoolConfig(PyBrokerIpConfigEntity c) {
        if (c == null) return -1;
        int score = 0;
        boolean server = isDefaultServerIp(c.getIpAddress());
        boolean hasProxy = c.getProxyPort() != null && c.getProxyPort() > 0;
        if (server && !hasProxy) score += 200;
        if (!server && hasProxy) score += 100;
        if (Boolean.TRUE.equals(c.getWhitelistCompatible())) score += 50;
        if (c.getVerifiedExitIp() != null && !c.getVerifiedExitIp().isBlank()) score += 20;
        if (c.getProxyUsername() != null && !c.getProxyUsername().isBlank()) score += 10;
        if (c.getProxyPassword() != null && !c.getProxyPassword().isBlank()) score += 5;
        if (!Boolean.FALSE.equals(c.getEnabled())) score += 2;
        return score;
    }

    private Map<String, String> buildConfigExitIpMap() {
        Map<String, String> map = new HashMap<>();
        for (PyBrokerIpConfigEntity cfg : pyBrokerIpConfigRepository.findAllByOrderByIdAsc()) {
            if (cfg.getIpAddress() != null) {
                map.put(extractIpAddress(cfg.getIpAddress().trim()), effectiveExitIp(cfg));
            }
        }
        return map;
    }

    private static final java.util.Set<String> DEMO_SEED_CLIENT_IDS = java.util.Set.of(
            "1100345678", "FP9876543", "AG789012", "ZR123456", "ZR442190",
            "UP654321", "UP662910", "MO554433", "PM998877", "GW332211",
            "GR887766", "GR88766"
    );

    private boolean isFakeDemoClientId(String rawCid) {
        if (rawCid == null) return true;
        String cid = rawCid.trim().toUpperCase();
        return cid.isEmpty() || "NONE".equals(cid) || cid.matches("^PY-\\d+$") || DEMO_SEED_CLIENT_IDS.contains(cid);
    }

    private boolean isFakeDemoAccount(PyBrokerAccountEntity acc) {
        if (acc == null || isFakeDemoClientId(acc.getClientId())) {
            return true;
        }
        try {
            if (acc.getPyUser() != null) {
                String fullName = acc.getPyUser().getFullName() != null ? acc.getPyUser().getFullName().trim() : "";
                String phone = acc.getPyUser().getPhoneNumber() != null ? acc.getPyUser().getPhoneNumber().trim() : "";
                if ("Demo Trader".equalsIgnoreCase(fullName) || "9999999999".equals(phone)) {
                    return true;
                }
            }
        } catch (Exception ignored) {
            // Lazy PyUser proxy might not be initialized in unit tests
        }
        return false;
    }

    private Set<String> collectUsedProxyIpsForBroker(BrokerType brokerType, String excludeConnectionKey) {
        Set<String> used = new HashSet<>();
        if (brokerType == null) return used;
        String normExclude = normalizeConnectionKey(brokerType, excludeConnectionKey);

        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByBrokerTypeAndActiveTrueOrderBySequenceNumberAsc(brokerType)) {
                if (isFakeDemoClientId(alloc.getConnectionKey())) {
                    continue;
                }
                if (!normExclude.isEmpty() && normExclude.equalsIgnoreCase(alloc.getConnectionKey())) {
                    continue;
                }
                if (alloc.getProxyIp() != null && !alloc.getProxyIp().isBlank()) {
                    used.add(extractIpAddress(alloc.getProxyIp().trim()));
                }
            }
        }
        if (pyBrokerAccountRepository != null) {
            for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findByActiveAndBrokerType(true, brokerType)) {
                if (isFakeDemoAccount(acc)) {
                    continue;
                }
                if (!normExclude.isEmpty() && acc.getClientId() != null
                        && normExclude.equalsIgnoreCase(acc.getClientId().trim())) {
                    continue;
                }
                if (acc.getBrokerRegisteredIp() != null && !acc.getBrokerRegisteredIp().isBlank()) {
                    used.add(extractIpAddress(acc.getBrokerRegisteredIp().trim()));
                }
            }
        }
        return used;
    }

    private Set<String> collectUsedExitIpsForBroker(BrokerType brokerType, String excludeConnectionKey) {
        Set<String> usedExitIps = new HashSet<>();
        if (brokerType == null) return usedExitIps;
        String normExclude = normalizeConnectionKey(brokerType, excludeConnectionKey);
        Map<String, String> cfgExitByProxyIp = buildConfigExitIpMap();

        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByBrokerTypeAndActiveTrueOrderBySequenceNumberAsc(brokerType)) {
                if (isFakeDemoClientId(alloc.getConnectionKey())) {
                    continue;
                }
                if (!normExclude.isEmpty() && normExclude.equalsIgnoreCase(alloc.getConnectionKey())) {
                    continue;
                }
                String exit = effectiveExitIp(alloc);
                if (!exit.isBlank()) {
                    usedExitIps.add(exit);
                }
            }
        }
        if (pyBrokerAccountRepository != null) {
            for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findByActiveAndBrokerType(true, brokerType)) {
                if (isFakeDemoAccount(acc)) {
                    continue;
                }
                if (!normExclude.isEmpty() && acc.getClientId() != null
                        && normExclude.equalsIgnoreCase(acc.getClientId().trim())) {
                    continue;
                }
                if (acc.getBrokerRegisteredIp() != null && !acc.getBrokerRegisteredIp().isBlank()) {
                    String proxyIp = extractIpAddress(acc.getBrokerRegisteredIp().trim());
                    usedExitIps.add(proxyIp);
                    String mappedExit = cfgExitByProxyIp.get(proxyIp);
                    if (mappedExit != null && !mappedExit.isBlank()) {
                        usedExitIps.add(mappedExit);
                    }
                }
            }
        }
        return usedExitIps;
    }

    private long getCurrentCounter(BrokerType brokerType) {
        if (brokerType == null || counterRepository == null) return 0L;
        long stored = counterRepository.findByBrokerType(brokerType)
                .map(PyBrokerIpCounterEntity::getLastSequence)
                .orElse(0L);
        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByBrokerTypeOrderBySequenceNumberAsc(brokerType)) {
                if (alloc.getSequenceNumber() != null && alloc.getSequenceNumber() > stored) {
                    stored = alloc.getSequenceNumber();
                }
            }
        }
        return stored;
    }

    private PyBrokerIpCounterEntity incrementCounter(BrokerType brokerType) {
        long current = getCurrentCounter(brokerType);
        PyBrokerIpCounterEntity counter = counterRepository.findByBrokerType(brokerType)
                .orElseGet(() -> {
                    PyBrokerIpCounterEntity c = new PyBrokerIpCounterEntity();
                    c.setBrokerType(brokerType);
                    c.setLastSequence(0L);
                    return c;
                });
        counter.setLastSequence(current + 1L);
        return counterRepository.save(counter);
    }

    private Set<Long> collectUsedProxyConfigIdsForBroker(BrokerType brokerType, String excludeConnectionKey) {
        Set<Long> usedIds = new HashSet<>();
        if (brokerType == null) return usedIds;
        String normExclude = normalizeConnectionKey(brokerType, excludeConnectionKey);

        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByBrokerTypeAndActiveTrueOrderBySequenceNumberAsc(brokerType)) {
                if (!normExclude.isEmpty() && normExclude.equalsIgnoreCase(alloc.getConnectionKey())) {
                    continue;
                }
                if (alloc.getProxyConfigId() != null) {
                    usedIds.add(alloc.getProxyConfigId());
                }
            }
        }
        if (pyBrokerAccountRepository != null && pyBrokerIpConfigRepository != null) {
            for (PyBrokerAccountEntity acc : pyBrokerAccountRepository.findByActiveAndBrokerType(true, brokerType)) {
                if (!normExclude.isEmpty() && acc.getClientId() != null
                        && normExclude.equalsIgnoreCase(acc.getClientId().trim())) {
                    continue;
                }
                if (acc.getBrokerRegisteredIp() != null && !acc.getBrokerRegisteredIp().isBlank()) {
                    String accIp = extractIpAddress(acc.getBrokerRegisteredIp().trim());
                    pyBrokerIpConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(accIp)
                            .or(() -> {
                                List<PyBrokerIpConfigEntity> matches = pyBrokerIpConfigRepository.findAllByIpAddressOrderByIdAsc(accIp);
                                return matches.size() == 1 ? Optional.of(matches.get(0)) : Optional.empty();
                            })
                            .ifPresent(cfg -> {
                                if (cfg.getId() != null) usedIds.add(cfg.getId());
                            });
                }
            }
        }
        return usedIds;
    }

    private Optional<PyBrokerIpConfigEntity> findFirstAvailableCandidate(
            BrokerType brokerType,
            String excludeConnectionKey,
            List<PyBrokerIpConfigEntity> orderedPool,
            boolean verifyLive) {
        Set<Long> usedConfigIds = collectUsedProxyConfigIdsForBroker(brokerType, excludeConnectionKey);
        Set<String> usedProxyIps = collectUsedProxyIpsForBroker(brokerType, excludeConnectionKey);
        Set<String> usedExitIps = collectUsedExitIpsForBroker(brokerType, excludeConnectionKey);

        for (PyBrokerIpConfigEntity candidate : orderedPool) {
            String proxyIp = extractIpAddress(candidate.getIpAddress().trim());
            boolean hasProxyPort = candidate.getProxyPort() != null && candidate.getProxyPort() > 0;
            if (verifyLive && brokerProxyHttpService != null && hasProxyPort) {
                BrokerProxyHttpService.ProxyVerificationResult res =
                        brokerProxyHttpService.verifyProxyAndCompatibility(candidate, brokerType, false);
                if (!res.reachable() || !res.whitelistCompatible()) {
                    continue;
                }
            }
            String exitIp = effectiveExitIp(candidate);
            boolean exclusive = isExclusiveRequired(candidate);
            if (exclusive) {
                if (candidate.getId() != null && usedConfigIds.contains(candidate.getId())) {
                    continue;
                }
                if (!exitIp.isBlank() && usedExitIps.contains(exitIp)) {
                    continue;
                }
                // Non-proxy direct IPs (or proxies whose exit IP equals ingress IP) also reject same proxyIp reuse
                if (!hasProxyPort && usedProxyIps.contains(proxyIp)) {
                    continue;
                }
            }
            return Optional.of(candidate);
        }
        return Optional.empty();
    }

    /**
     * Backward-compatible read-only next-candidate selector for a broker without mutating DB counters.
     * Never allocates the same exclusive proxy exit IP twice for the same broker.
     */
    public synchronized PyBrokerIpConfigEntity allocateNextIpForBroker(BrokerType brokerType) {
        BrokerType effectiveBroker = brokerType != null ? brokerType : BrokerType.ANGELONE;
        List<PyBrokerIpConfigEntity> pool = getOrderedPoolForAllocation();
        if (pool.isEmpty()) {
            throw new IllegalStateException("No proxy or static IP is configured in IP Manager for " + effectiveBroker);
        }
        return findFirstAvailableCandidate(effectiveBroker, null, pool, false)
                .orElseThrow(() -> new IllegalStateException(
                        "No unused proxy exit IP available for " + effectiveBroker
                                + ". Exclusive allocation prevents reusing an already-allocated exit IP."));
    }

    /**
     * Broker-wise first-come, first-served proxy IP allocation with DB persistence and reconnection reuse.
     * - Maintains a separate counter per brokerType.
     * - Reuses existing allocation when the same (brokerType, connectionKey) reconnects without incrementing counter.
     * - Never allocates the same proxy exit IP twice where exclusive allocation is required.
     */
    @Transactional
    public synchronized AllocationOutcome allocateOrReuseForConnection(
            BrokerType brokerType,
            String connectionKey,
            Long brokerAccountId,
            String requestedIp,
            boolean verifyLive) {

        BrokerType effectiveBroker = brokerType != null ? brokerType : BrokerType.ANGELONE;
        String normKey = normalizeConnectionKey(effectiveBroker, connectionKey);
        if (normKey.isEmpty()) {
            throw new IllegalArgumentException("Connection key / clientId is required for broker IP allocation");
        }

        // 1. Reconnection path: reuse existing allocation if this connection already has one
        if (allocationRepository != null) {
            Optional<PyBrokerIpAllocationEntity> existingOpt =
                    allocationRepository.findByBrokerTypeAndConnectionKey(effectiveBroker, normKey);
            if (existingOpt.isPresent()) {
                PyBrokerIpAllocationEntity existing = existingOpt.get();
                String requestedClean = requestedIp != null ? extractIpAddress(requestedIp.trim()) : "";
                boolean explicitDifferentIp = !requestedClean.isEmpty()
                        && !"AUTO".equalsIgnoreCase(requestedClean)
                        && !requestedClean.equals(extractIpAddress(existing.getProxyIp()))
                        && !requestedClean.equals(extractIpAddress(existing.getVerifiedExitIp()))
                        && !requestedClean.equals(extractIpAddress(existing.getWhitelistIp()));

                if (!explicitDifferentIp) {
                    PyBrokerIpConfigEntity cfg = resolveConfigForAllocation(existing);
                    if (cfg != null && !Boolean.FALSE.equals(cfg.getEnabled())) {
                        String candidateExit = effectiveExitIp(cfg);
                        Set<String> otherUsedExits = collectUsedExitIpsForBroker(effectiveBroker, normKey);
                        if (!isExclusiveRequired(cfg) || !otherUsedExits.contains(candidateExit)) {
                            if (verifyLive && brokerProxyHttpService != null && cfg.getProxyPort() != null && cfg.getProxyPort() > 0) {
                                brokerProxyHttpService.verifyProxyAndCompatibility(cfg, effectiveBroker, false);
                            }
                            syncAllocationWithConfig(existing, cfg, brokerAccountId);
                            PyBrokerIpAllocationEntity saved = allocationRepository.save(existing);
                            long counterVal = getCurrentCounter(effectiveBroker);
                            log.info("[IP-ALLOC] Reused existing assignment | broker={} conn={} seq={} proxy={} exitIp={}",
                                    effectiveBroker, normKey, saved.getSequenceNumber(), saved.getProxyIp(), saved.getVerifiedExitIp());
                            return new AllocationOutcome(cfg, saved, true, counterVal);
                        }
                    }
                }
            }
        }

        // 2. Legacy account without allocation row yet: preserve its existing IP if compatible & non-colliding
        if (pyBrokerAccountRepository != null) {
            Optional<PyBrokerAccountEntity> existingAccOpt = pyBrokerAccountRepository.findByClientIdIgnoreCase(normKey);
            if (existingAccOpt.isPresent()) {
                PyBrokerAccountEntity existingAcc = existingAccOpt.get();
                if (existingAcc.getBrokerType() == effectiveBroker
                        && existingAcc.getBrokerRegisteredIp() != null
                        && !existingAcc.getBrokerRegisteredIp().isBlank()
                        && !IpPoolSanitizerRunner.isFakeOrLoopback(existingAcc.getBrokerRegisteredIp())) {
                    String accIp = extractIpAddress(existingAcc.getBrokerRegisteredIp().trim());
                    PyBrokerIpConfigEntity cfg = pyBrokerIpConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(accIp)
                            .or(() -> pyBrokerIpConfigRepository.findByIpAddress(accIp))
                            .orElse(null);
                    String exit = cfg != null ? effectiveExitIp(cfg) : accIp;
                    Set<Long> otherUsedIds = collectUsedProxyConfigIdsForBroker(effectiveBroker, normKey);
                    Set<String> otherUsedExits = collectUsedExitIpsForBroker(effectiveBroker, normKey);
                    if (cfg != null
                            && (!isExclusiveRequired(cfg)
                                || ((cfg.getId() == null || !otherUsedIds.contains(cfg.getId())) && !otherUsedExits.contains(exit)))) {
                        PyBrokerIpAllocationEntity saved = persistNewAllocationRecord(
                                effectiveBroker, normKey, existingAcc.getClientId(),
                                existingAcc.getId(), cfg);
                        return new AllocationOutcome(cfg, saved, true, getCurrentCounter(effectiveBroker));
                    }
                }
            }
        }

        // 3. Genuine new connection allocation
        PyBrokerIpConfigEntity chosen;
        String requestedClean = requestedIp != null ? extractIpAddress(requestedIp.trim()) : "";
        if (!requestedClean.isEmpty() && !"AUTO".equalsIgnoreCase(requestedClean)) {
            ApiResponse<PyBrokerIpConfigEntity> validation = validateIpForAccount(requestedIp, effectiveBroker, normKey);
            if (!"SUCCESS".equals(validation.getStatus()) || validation.getData() == null) {
                throw new IllegalStateException(validation.getMessage());
            }
            chosen = validation.getData();
            if (verifyLive && brokerProxyHttpService != null && chosen.getProxyPort() != null && chosen.getProxyPort() > 0) {
                BrokerProxyHttpService.ProxyVerificationResult res =
                        brokerProxyHttpService.verifyProxyAndCompatibility(chosen, effectiveBroker, false);
                if (!res.reachable() || !res.whitelistCompatible()) {
                    throw new IllegalStateException("Proxy whitelist compatibility check failed: " + res.message());
                }
                Set<String> usedExits = collectUsedExitIpsForBroker(effectiveBroker, normKey);
                if (isExclusiveRequired(chosen) && usedExits.contains(res.verifiedExitIp())) {
                    throw new IllegalStateException("Proxy exit IP " + res.verifiedExitIp()
                            + " is already allocated exclusively for " + effectiveBroker);
                }
            }
        } else {
            List<PyBrokerIpConfigEntity> pool = getOrderedPoolForAllocation();
            if (pool.isEmpty()) {
                throw new IllegalStateException("No proxy or static IP configured in IP Manager for " + effectiveBroker);
            }
            chosen = findFirstAvailableCandidate(effectiveBroker, normKey, pool, verifyLive)
                    .orElseThrow(() -> new IllegalStateException(
                            "No unused exclusive proxy exit IP available for " + effectiveBroker
                                    + " (pool exhausted). Add another proxy in IP Manager."));
        }

        PyBrokerIpAllocationEntity saved = persistNewAllocationRecord(
                effectiveBroker, normKey, connectionKey.trim(), brokerAccountId, chosen);
        log.info("[IP-ALLOC] Allocated NEW FCFS IP | broker={} conn={} seq={} proxy={} exitIp={}",
                effectiveBroker, normKey, saved.getSequenceNumber(), saved.getProxyIp(), saved.getVerifiedExitIp());
        return new AllocationOutcome(chosen, saved, false, getCurrentCounter(effectiveBroker));
    }

    private PyBrokerIpAllocationEntity persistNewAllocationRecord(
            BrokerType brokerType,
            String normKey,
            String rawClientId,
            Long brokerAccountId,
            PyBrokerIpConfigEntity cfg) {
        if (counterRepository == null || allocationRepository == null) {
            PyBrokerIpAllocationEntity transientAlloc = new PyBrokerIpAllocationEntity();
            transientAlloc.setBrokerType(brokerType);
            transientAlloc.setConnectionKey(normKey);
            transientAlloc.setClientId(rawClientId);
            transientAlloc.setBrokerAccountId(brokerAccountId);
            transientAlloc.setSequenceNumber(1L);
            transientAlloc.setProxyConfigId(cfg.getId());
            transientAlloc.setProxyIp(cfg.getIpAddress());
            transientAlloc.setProxyPort(cfg.getProxyPort());
            transientAlloc.setVerifiedExitIp(effectiveExitIp(cfg));
            transientAlloc.setWhitelistIp(effectiveExitIp(cfg));
            transientAlloc.setExclusiveRequired(isExclusiveRequired(cfg));
            transientAlloc.setWhitelistCompatible(cfg.getWhitelistCompatible());
            transientAlloc.setVerificationMessage(cfg.getVerificationMessage());
            transientAlloc.setActive(true);
            return transientAlloc;
        }

        PyBrokerIpAllocationEntity alloc = allocationRepository.findByBrokerTypeAndConnectionKey(brokerType, normKey)
                .orElse(null);
        long seq;
        if (alloc == null) {
            PyBrokerIpCounterEntity counter = incrementCounter(brokerType);
            seq = counter.getLastSequence();
            alloc = new PyBrokerIpAllocationEntity();
            alloc.setBrokerType(brokerType);
            alloc.setConnectionKey(normKey);
            alloc.setSequenceNumber(seq);
        }
        alloc.setClientId(rawClientId);
        syncAllocationWithConfig(alloc, cfg, brokerAccountId);
        return allocationRepository.save(alloc);
    }

    private PyBrokerIpConfigEntity resolveConfigForAllocation(PyBrokerIpAllocationEntity alloc) {
        if (alloc.getProxyConfigId() != null) {
            Optional<PyBrokerIpConfigEntity> byId = pyBrokerIpConfigRepository.findById(alloc.getProxyConfigId());
            if (byId.isPresent()) return byId.get();
        }
        if (alloc.getProxyIp() != null) {
            return pyBrokerIpConfigRepository.findByIpAddress(extractIpAddress(alloc.getProxyIp())).orElse(null);
        }
        return null;
    }

    private void syncAllocationWithConfig(
            PyBrokerIpAllocationEntity alloc,
            PyBrokerIpConfigEntity cfg,
            Long brokerAccountId) {
        if (brokerAccountId != null) {
            alloc.setBrokerAccountId(brokerAccountId);
        }
        alloc.setProxyConfigId(cfg.getId());
        alloc.setProxyIp(extractIpAddress(cfg.getIpAddress()));
        alloc.setProxyPort(cfg.getProxyPort());
        String exit = effectiveExitIp(cfg);
        alloc.setVerifiedExitIp(exit);
        alloc.setWhitelistIp(exit);
        alloc.setExclusiveRequired(isExclusiveRequired(cfg));
        alloc.setWhitelistCompatible(cfg.getWhitelistCompatible() != null
                ? cfg.getWhitelistCompatible()
                : BrokerProxyHttpService.isPublicStaticIpv4(exit));
        alloc.setVerificationMessage(cfg.getVerificationMessage());
        alloc.setActive(true);
        alloc.setLastAssignedAt(LocalDateTime.now());
    }

    @Transactional
    public void recordReconnectUsage(PyBrokerAccountEntity account, boolean verifyLive) {
        if (account == null || account.getBrokerType() == null || account.getClientId() == null) {
            return;
        }
        if (account.getBrokerRegisteredIp() == null || account.getBrokerRegisteredIp().isBlank()) {
            return;
        }
        try {
            allocateOrReuseForConnection(
                    account.getBrokerType(),
                    account.getClientId(),
                    account.getId(),
                    account.getBrokerRegisteredIp(),
                    verifyLive);
        } catch (Exception e) {
            log.warn("[IP-ALLOC] Reconnect allocation sync skipped for {}: {}", account.getClientId(), e.getMessage());
        }
    }

    @Transactional
    public void releaseAllocationForConnection(BrokerType brokerType, String connectionKey) {
        if (allocationRepository == null || brokerType == null || connectionKey == null || connectionKey.isBlank()) {
            return;
        }
        String normKey = normalizeConnectionKey(brokerType, connectionKey);
        allocationRepository.findByBrokerTypeAndConnectionKey(brokerType, normKey)
                .ifPresent(allocationRepository::delete);
    }

    @Transactional
    public void deactivateAllocationForConnection(BrokerType brokerType, String connectionKey) {
        if (allocationRepository == null || brokerType == null || connectionKey == null || connectionKey.isBlank()) {
            return;
        }
        String normKey = normalizeConnectionKey(brokerType, connectionKey);
        allocationRepository.findByBrokerTypeAndConnectionKey(brokerType, normKey)
                .ifPresent(a -> {
                    a.setActive(false);
                    allocationRepository.save(a);
                });
    }

    /**
     * Read-only preview of the next IP for a broker (or existing assignment if clientId reconnects).
     * Never mutates broker sequence counters.
     */
    public Map<String, Object> previewNextIpForBroker(BrokerType brokerType) {
        return previewNextIpForBroker(brokerType, null);
    }

    public Map<String, Object> previewNextIpForBroker(BrokerType brokerType, String connectionKey) {
        BrokerType effectiveBroker = brokerType != null ? brokerType : BrokerType.ANGELONE;
        List<PyBrokerIpConfigEntity> pool = getOrderedPoolForAllocation();
        long currentCounter = getCurrentCounter(effectiveBroker);
        String normKey = normalizeConnectionKey(effectiveBroker, connectionKey);

        Map<String, Object> info = new LinkedHashMap<>();
        info.put("brokerType", effectiveBroker.name());
        info.put("brokerCounter", currentCounter);
        info.put("poolSize", pool.size());

        // Check reconnection reuse first
        if (!normKey.isEmpty() && allocationRepository != null) {
            Optional<PyBrokerIpAllocationEntity> existingOpt =
                    allocationRepository.findByBrokerTypeAndConnectionKey(effectiveBroker, normKey);
            if (existingOpt.isPresent()) {
                PyBrokerIpAllocationEntity alloc = existingOpt.get();
                PyBrokerIpConfigEntity cfg = resolveConfigForAllocation(alloc);
                int idx = indexInPool(pool, alloc.getProxyIp());
                info.put("ipAddress", alloc.getProxyIp());
                info.put("proxyIp", alloc.getProxyIp());
                info.put("verifiedExitIp", alloc.getVerifiedExitIp() != null ? alloc.getVerifiedExitIp() : alloc.getProxyIp());
                info.put("whitelistIp", alloc.getWhitelistIp() != null ? alloc.getWhitelistIp() : alloc.getProxyIp());
                info.put("portNo", cfg != null && cfg.getPortNo() != null ? cfg.getPortNo() : 8082);
                info.put("proxyPort", alloc.getProxyPort());
                info.put("poolIndex", idx);
                info.put("sequenceNumber", alloc.getSequenceNumber());
                info.put("reused", true);
                info.put("exhausted", false);
                info.put("usedCountForBroker", 1L);
                info.put("whitelistCompatible", alloc.getWhitelistCompatible());
                return info;
            }
        }

        Optional<PyBrokerIpConfigEntity> candidateOpt = pool.isEmpty()
                ? Optional.empty()
                : findFirstAvailableCandidate(effectiveBroker, normKey, pool, false);

        if (candidateOpt.isEmpty()) {
            info.put("ipAddress", "");
            info.put("verifiedExitIp", "");
            info.put("whitelistIp", "");
            info.put("portNo", 8082);
            info.put("poolIndex", 0);
            info.put("nextSequence", currentCounter + 1L);
            info.put("reused", false);
            info.put("exhausted", true);
            info.put("usedCountForBroker", (long) collectUsedExitIpsForBroker(effectiveBroker, normKey).size());
            info.put("message", "No unused exclusive proxy exit IP available for " + effectiveBroker);
            return info;
        }

        PyBrokerIpConfigEntity chosen = candidateOpt.get();
        int idx = indexInPool(pool, chosen.getIpAddress());
        String exit = effectiveExitIp(chosen);

        info.put("ipAddress", chosen.getIpAddress());
        info.put("proxyIp", chosen.getIpAddress());
        info.put("verifiedExitIp", exit);
        info.put("whitelistIp", exit);
        info.put("portNo", chosen.getPortNo() != null ? chosen.getPortNo() : 8082);
        info.put("proxyPort", chosen.getProxyPort());
        info.put("poolIndex", idx);
        info.put("nextSequence", currentCounter + 1L);
        info.put("reused", false);
        info.put("exhausted", false);
        info.put("usedCountForBroker", 0L);
        info.put("whitelistCompatible", chosen.getWhitelistCompatible() != null
                ? chosen.getWhitelistCompatible()
                : BrokerProxyHttpService.isPublicStaticIpv4(exit));
        return info;
    }

    private int indexInPool(List<PyBrokerIpConfigEntity> pool, String ip) {
        String norm = extractIpAddress(ip);
        for (int i = 0; i < pool.size(); i++) {
            if (extractIpAddress(pool.get(i).getIpAddress()).equals(norm)) {
                return i + 1;
            }
        }
        return 1;
    }

    public boolean hasOtherFreePoolIpForBroker(String ip, BrokerType brokerType) {
        List<PyBrokerIpConfigEntity> pool = getOrderedPoolForAllocation();
        if (pool.size() <= 1 || brokerType == null) return false;
        String currentNorm = extractIpAddress(ip);
        PyBrokerIpConfigEntity currentCfg = pyBrokerIpConfigRepository.findByIpAddress(currentNorm).orElse(null);
        String currentExit = currentCfg != null ? effectiveExitIp(currentCfg) : currentNorm;
        Set<String> usedProxyIps = collectUsedProxyIpsForBroker(brokerType, null);
        Set<String> usedExitIps = collectUsedExitIpsForBroker(brokerType, null);
        if (!usedProxyIps.contains(currentNorm) && !usedExitIps.contains(currentExit)) {
            return false;
        }
        return findFirstAvailableCandidate(brokerType, null, pool, false).isPresent();
    }

    public Map<String, Object> getBrokerAllocationSummary() {
        List<PyBrokerIpCounterEntity> counters = counterRepository != null
                ? counterRepository.findAllByOrderByBrokerTypeAsc()
                : List.of();
        List<PyBrokerIpAllocationEntity> allocations = allocationRepository != null
                ? allocationRepository.findAllByOrderByBrokerTypeAscSequenceNumberAsc()
                : List.of();

        Map<String, Long> counterMap = new LinkedHashMap<>();
        for (PyBrokerIpCounterEntity c : counters) {
            counterMap.put(c.getBrokerType().name(), c.getLastSequence());
        }
        for (PyBrokerIpAllocationEntity a : allocations) {
            counterMap.putIfAbsent(a.getBrokerType().name(), a.getSequenceNumber());
            if (a.getSequenceNumber() > counterMap.get(a.getBrokerType().name())) {
                counterMap.put(a.getBrokerType().name(), a.getSequenceNumber());
            }
        }

        List<Map<String, Object>> allocList = new ArrayList<>();
        for (PyBrokerIpAllocationEntity a : allocations) {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("id", a.getId());
            row.put("brokerType", a.getBrokerType().name());
            row.put("connectionKey", a.getConnectionKey());
            row.put("clientId", a.getClientId());
            row.put("sequenceNumber", a.getSequenceNumber());
            row.put("proxyIp", a.getProxyIp());
            row.put("proxyPort", a.getProxyPort());
            row.put("verifiedExitIp", a.getVerifiedExitIp());
            row.put("whitelistIp", a.getWhitelistIp());
            row.put("exclusiveRequired", a.getExclusiveRequired());
            row.put("whitelistCompatible", a.getWhitelistCompatible());
            row.put("verificationMessage", a.getVerificationMessage());
            row.put("active", a.getActive());
            row.put("lastAssignedAt", a.getLastAssignedAt() != null ? a.getLastAssignedAt().toString() : null);
            allocList.add(row);
        }

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("counters", counterMap);
        out.put("allocations", allocList);
        return out;
    }

    public ApiResponse<Map<String, Object>> verifyProxyAndWhitelist(
            String ipAddress,
            BrokerType brokerType,
            String expectedWhitelistIp,
            boolean checkBrokerEndpoint) {
        String norm = extractIpAddress(ipAddress == null ? "" : ipAddress.trim());
        Optional<PyBrokerIpConfigEntity> opt = pyBrokerIpConfigRepository.findByIpAddress(norm);
        if (opt.isEmpty() || opt.get().getProxyPort() == null || opt.get().getProxyPort() <= 0) {
            Optional<PyBrokerIpConfigEntity> byExit = pyBrokerIpConfigRepository.findFirstByVerifiedExitIp(norm);
            if (byExit.isPresent() && byExit.get().getProxyPort() != null && byExit.get().getProxyPort() > 0) {
                opt = byExit;
                norm = extractIpAddress(byExit.get().getIpAddress());
            }
        }
        if (opt.isEmpty()) {
            return ApiResponse.error(404, "IP/Proxy not found in pool: " + norm);
        }
        PyBrokerIpConfigEntity cfg = opt.get();
        if (brokerProxyHttpService == null) {
            return ApiResponse.error(500, "Proxy HTTP verification service unavailable");
        }
        BrokerProxyHttpService.ProxyVerificationResult res =
                brokerProxyHttpService.verifyProxyAndCompatibility(cfg, brokerType, checkBrokerEndpoint);

        boolean compatible = res.whitelistCompatible();
        String msg = res.message();
        String actualExit = res.verifiedExitIp();

        if (expectedWhitelistIp != null && !expectedWhitelistIp.isBlank()) {
            String expectedClean = extractIpAddress(expectedWhitelistIp.trim());
            if (actualExit == null || !expectedClean.equals(actualExit)) {
                compatible = false;
                msg = "Whitelist mismatch: expected " + expectedClean + ", but actual outgoing IP is "
                        + (actualExit != null ? actualExit : "unreachable") + ".";
            }
        }

        // Propagate verified exit IP & compatibility onto allocations linked to this proxy config ID
        syncExitIpPropagation(cfg.getId(), norm, actualExit, compatible, msg);

        Map<String, Object> payload = new LinkedHashMap<>(res.toMap());
        payload.put("whitelistCompatible", compatible);
        payload.put("message", msg);
        return compatible
                ? ApiResponse.success(msg, payload)
                : ApiResponse.error(422, msg);
    }

    @Transactional
    public void syncExitIpPropagation(String proxyIp, String actualExitIp, boolean compatible, String msg) {
        syncExitIpPropagation(null, proxyIp, actualExitIp, compatible, msg);
    }

    @Transactional
    public void syncExitIpPropagation(Long proxyConfigId, String proxyIp, String actualExitIp, boolean compatible, String msg) {
        if (proxyIp == null || proxyIp.isBlank() || actualExitIp == null || actualExitIp.isBlank()) {
            return;
        }
        String normProxy = extractIpAddress(proxyIp.trim());
        String normExit = extractIpAddress(actualExitIp.trim());
        // Remove any phantom unproxied entry accidentally created with the NAT exit IP
        if (!normExit.equals(normProxy)) {
            for (PyBrokerIpConfigEntity phantom : pyBrokerIpConfigRepository.findAllByIpAddressOrderByIdAsc(normExit)) {
                if (phantom.getProxyPort() == null || phantom.getProxyPort() <= 0) {
                    pyBrokerIpConfigRepository.delete(phantom);
                    log.info("[IP-POOL] Removed unproxied shadow row {} mapped via proxy {}", normExit, normProxy);
                }
            }
        }
        if (allocationRepository != null) {
            List<PyBrokerIpAllocationEntity> affected = allocationRepository.findAllByOrderByBrokerTypeAscSequenceNumberAsc();
            for (PyBrokerIpAllocationEntity alloc : affected) {
                boolean matchById = proxyConfigId != null && proxyConfigId.equals(alloc.getProxyConfigId());
                boolean matchByIpFallback = proxyConfigId == null
                        && (normProxy.equals(extractIpAddress(alloc.getProxyIp()))
                        || normExit.equals(extractIpAddress(alloc.getProxyIp())));
                if (matchById || matchByIpFallback) {
                    alloc.setProxyIp(normProxy);
                    alloc.setVerifiedExitIp(normExit);
                    alloc.setWhitelistIp(normExit);
                    alloc.setWhitelistCompatible(compatible);
                    alloc.setVerificationMessage(msg);
                    allocationRepository.save(alloc);
                }
            }
        }
    }

    @Transactional
    public ApiResponse<List<String>> removeIpAddress(String ipAddress) {
        String raw = ipAddress == null ? "" : ipAddress.trim();
        Optional<PyBrokerIpConfigEntity> opt = Optional.empty();
        if (raw.startsWith("id:")) {
            try {
                opt = pyBrokerIpConfigRepository.findById(Long.parseLong(raw.substring(3).trim()));
            } catch (NumberFormatException ignored) {
            }
        }
        String norm = extractIpAddress(raw);
        if (opt.isEmpty()) {
            opt = pyBrokerIpConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(norm);
        }
        if (opt.isEmpty()) {
            opt = pyBrokerIpConfigRepository.findByIpAddress(norm);
        }
        if (opt.isEmpty()) {
            return ApiResponse.error(404, "IP address not found in pool: " + norm);
        }
        PyBrokerIpConfigEntity target = opt.get();
        pyBrokerIpConfigRepository.delete(target);
        if (brokerProxyHttpService != null) {
            brokerProxyHttpService.evictIp(target.getIpAddress());
            if (target.getVerifiedExitIp() != null) {
                brokerProxyHttpService.evictIp(target.getVerifiedExitIp());
            }
        }
        return ApiResponse.success("Removed IP " + norm + " from pool", getAllIpAddresses());
    }

    public ApiResponse<PyBrokerIpConfigEntity> validateIpForAccount(String ip, BrokerType brokerType) {
        return validateIpForAccount(ip, brokerType, null);
    }

    public ApiResponse<PyBrokerIpConfigEntity> validateIpForAccount(String ip, BrokerType brokerType, String excludeConnectionKey) {
        if (ip == null || ip.isBlank() || "AUTO".equalsIgnoreCase(ip.trim())) {
            try {
                PyBrokerIpConfigEntity autoAllocated = allocateNextIpForBroker(brokerType);
                return ApiResponse.success(
                        "Auto-assigned Static IP " + autoAllocated.getIpAddress() + " for " + brokerType,
                        autoAllocated);
            } catch (IllegalStateException ex) {
                return ApiResponse.error(409, ex.getMessage());
            }
        }
        String rawIp = ip.trim();
        String ipAddress = extractIpAddress(rawIp);

        if (ipAddress == null || !ipAddress.matches("^((25[0-5]|(2[0-4]|1\\d|[1-9]|)\\d)\\.?\\b){4}$")) {
            return ApiResponse.error(400, "IP " + ipAddress
                    + " is not a valid IPv4 address. Please use a valid IP (e.g. 200.97.177.140 or a verified proxy IP).");
        }

        Set<Long> usedConfigIds = collectUsedProxyConfigIdsForBroker(brokerType, excludeConnectionKey);
        Set<String> usedProxyIps = collectUsedProxyIpsForBroker(brokerType, excludeConnectionKey);
        Set<String> usedExitIps = collectUsedExitIpsForBroker(brokerType, excludeConnectionKey);

        Optional<PyBrokerIpConfigEntity> ipConfigOpt = pyBrokerIpConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(ipAddress)
                .filter(c -> c.getProxyPort() != null && c.getProxyPort() > 0);
        if (ipConfigOpt.isEmpty()) {
            List<PyBrokerIpConfigEntity> byIp = pyBrokerIpConfigRepository.findAllByIpAddressOrderByIdAsc(ipAddress);
            if (!byIp.isEmpty()) {
                ipConfigOpt = byIp.stream()
                        .filter(c -> !Boolean.FALSE.equals(c.getEnabled()))
                        .filter(c -> {
                            String candExit = effectiveExitIp(c);
                            return (c.getId() == null || !usedConfigIds.contains(c.getId()))
                                    && (candExit.isBlank() || !usedExitIps.contains(candExit));
                        })
                        .findFirst()
                        .or(() -> Optional.of(byIp.get(0)));
            }
        }
        PyBrokerIpConfigEntity ipConfig;
        if (ipConfigOpt.isEmpty()) {
            PyBrokerIpConfigEntity newCfg = new PyBrokerIpConfigEntity();
            newCfg.setIpAddress(ipAddress);
            Integer parsedPort = extractPortNumber(rawIp);
            newCfg.setPortNo(parsedPort != null ? parsedPort : 8082);
            ipConfig = pyBrokerIpConfigRepository.save(newCfg);
        } else {
            ipConfig = ipConfigOpt.get();
        }
        String resolvedCfgIp = extractIpAddress(ipConfig.getIpAddress());

        String pinnedTarget = getPinnedStaticIpForClient(excludeConnectionKey);
        boolean isExplicitPinnedTarget = pinnedTarget != null
                && (pinnedTarget.equals(ipAddress) || pinnedTarget.equals(resolvedCfgIp));

        if (!isExplicitPinnedTarget && isExclusiveRequired(ipConfig)) {
            boolean hasProxyPort = ipConfig.getProxyPort() != null && ipConfig.getProxyPort() > 0;
            String candidateExit = effectiveExitIp(ipConfig);
            boolean configInUse = ipConfig.getId() != null && usedConfigIds.contains(ipConfig.getId());
            boolean exitInUse = !candidateExit.isBlank() && usedExitIps.contains(candidateExit);
            boolean directIpInUse = !hasProxyPort && (usedProxyIps.contains(resolvedCfgIp) || usedProxyIps.contains(ipAddress));
            if (configInUse || exitInUse || directIpInUse) {
                return ApiResponse.error(409, "Static IP "
                        + (!candidateExit.isBlank() ? candidateExit : resolvedCfgIp)
                        + " is already used by another " + brokerType
                        + " account. Each IP allows only 1 account per broker (you can reuse this IP for a different broker like Motilal, ProfitMart, Zerodha, or Upstox).");
            }
        }
        return ApiResponse.success("IP is valid and available for " + brokerType, ipConfig);
    }

    @Transactional
    public AllocationOutcome assignIpToAccount(
            BrokerType brokerType,
            String clientId,
            String requestedIp,
            boolean verifyLive) {
        AllocationOutcome outcome = allocateOrReuseForConnection(
                brokerType, clientId, null, requestedIp, verifyLive);
        PyBrokerIpConfigEntity chosen = outcome.ipConfig();
        String exit = effectiveExitIp(chosen);
        int port = chosen.getPortNo() != null ? chosen.getPortNo() : 8082;
        String formattedReg = exit + ":" + port;

        if (pyBrokerAccountRepository != null && clientId != null && !clientId.isBlank()) {
            pyBrokerAccountRepository.findByClientIdIgnoreCase(clientId.trim()).ifPresent(acc -> {
                acc.setBrokerRegisteredIp(formattedReg);
                pyBrokerAccountRepository.save(acc);
                if (childAccountRepository != null && acc.getPyUser() != null) {
                    childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(
                            acc.getPyUser().getId(), acc.getClientId().trim())
                            .ifPresent(child -> {
                                child.setStaticIp(exit);
                                childAccountRepository.save(child);
                            });
                }
            });
        }
        return outcome;
    }

    /**
     * Removes duplicate rows in py_broker_ip_config that share the same effective IP
     * (e.g. an IP saved both without proxy credentials and with proxy credentials, or repeated rows),
     * migrates allocation FK references to the winning row, and removes legacy unproxied gateway rows.
     */
    @Transactional
    public Map<String, Object> deduplicateIpPool() {
        List<PyBrokerIpConfigEntity> all = pyBrokerIpConfigRepository.findAllByOrderByIdAsc();
        if (all.isEmpty()) {
            return Map.of("removedCount", 0, "remainingPoolCount", 0, "uniqueIps", List.of());
        }

        // Group by effective exit IP (normalized IPv4)
        Map<String, List<PyBrokerIpConfigEntity>> byEffectiveIp = new LinkedHashMap<>();
        List<PyBrokerIpConfigEntity> toDelete = new ArrayList<>();
        for (PyBrokerIpConfigEntity cfg : all) {
            String raw = cfg.getIpAddress() != null ? extractIpAddress(cfg.getIpAddress().trim()) : "";
            if (raw.isBlank() || IpPoolSanitizerRunner.isFakeOrLoopback(raw)) {
                toDelete.add(cfg);
                continue;
            }
            boolean isServer = isDefaultServerIp(raw);
            boolean hasProxy = cfg.getProxyPort() != null && cfg.getProxyPort() > 0;
            // Remove unproxied legacy gateway shadow row (62.93.164.201 without proxy port)
            if (!hasProxy && !isServer && IpPoolSanitizerRunner.PROFITMART_STATIC_IP.equals(raw)) {
                toDelete.add(cfg);
                continue;
            }
            if (isServer) {
                boolean dirty = false;
                if (cfg.getProxyPort() != null) {
                    cfg.setProxyPort(null);
                    cfg.setProxyUsername(null);
                    cfg.setProxyPassword(null);
                    cfg.setProxyType(null);
                    dirty = true;
                }
                if (cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().equals(raw)) {
                    cfg.setVerifiedExitIp(null);
                    dirty = true;
                }
                if (!Boolean.TRUE.equals(cfg.getExclusiveIp())) {
                    cfg.setExclusiveIp(Boolean.TRUE);
                    dirty = true;
                }
                if (dirty) {
                    pyBrokerIpConfigRepository.save(cfg);
                }
            }
            String exit = effectiveExitIp(cfg);
            if (exit == null || exit.isBlank()) {
                exit = raw;
            }
            String key = poolGroupKey(cfg, exit);
            byEffectiveIp.computeIfAbsent(key, k -> new ArrayList<>()).add(cfg);
        }

        Map<Long, PyBrokerIpConfigEntity> remappedKeepers = new LinkedHashMap<>();
        List<String> uniqueIps = new ArrayList<>();
        for (Map.Entry<String, List<PyBrokerIpConfigEntity>> entry : byEffectiveIp.entrySet()) {
            List<PyBrokerIpConfigEntity> group = entry.getValue();
            PyBrokerIpConfigEntity keeper = group.get(0);
            int bestScore = scorePoolConfig(keeper);
            for (int i = 1; i < group.size(); i++) {
                PyBrokerIpConfigEntity cand = group.get(i);
                int s = scorePoolConfig(cand);
                if (s > bestScore) {
                    bestScore = s;
                    keeper = cand;
                }
            }
            // Merge useful metadata from duplicates onto keeper before deleting duplicates
            for (PyBrokerIpConfigEntity cand : group) {
                if (Objects.equals(cand.getId(), keeper.getId())) continue;
                if ((keeper.getPortNo() == null || keeper.getPortNo() == 8082)
                        && cand.getPortNo() != null && cand.getPortNo() != 8082) {
                    keeper.setPortNo(cand.getPortNo());
                }
                if ((keeper.getProxyUsername() == null || keeper.getProxyUsername().isBlank())
                        && cand.getProxyUsername() != null && !cand.getProxyUsername().isBlank()) {
                    keeper.setProxyUsername(cand.getProxyUsername());
                }
                if ((keeper.getProxyPassword() == null || keeper.getProxyPassword().isBlank())
                        && cand.getProxyPassword() != null && !cand.getProxyPassword().isBlank()) {
                    keeper.setProxyPassword(cand.getProxyPassword());
                }
                if (cand.getId() != null) {
                    remappedKeepers.put(cand.getId(), keeper);
                }
                toDelete.add(cand);
            }
            if (!Boolean.TRUE.equals(keeper.getExclusiveIp())) {
                keeper.setExclusiveIp(Boolean.TRUE);
            }
            pyBrokerIpConfigRepository.save(keeper);
            uniqueIps.add(entry.getKey());
        }

        if (!remappedKeepers.isEmpty() && allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findAllByOrderByBrokerTypeAscSequenceNumberAsc()) {
                if (alloc.getProxyConfigId() != null && remappedKeepers.containsKey(alloc.getProxyConfigId())) {
                    PyBrokerIpConfigEntity keeper = remappedKeepers.get(alloc.getProxyConfigId());
                    alloc.setProxyConfigId(keeper.getId());
                    alloc.setProxyIp(extractIpAddress(keeper.getIpAddress()));
                    alloc.setProxyPort(keeper.getProxyPort());
                    String exit = effectiveExitIp(keeper);
                    alloc.setVerifiedExitIp(exit);
                    alloc.setWhitelistIp(exit);
                    allocationRepository.save(alloc);
                }
            }
        }

        int removedCount = 0;
        for (PyBrokerIpConfigEntity dup : toDelete) {
            pyBrokerIpConfigRepository.delete(dup);
            removedCount++;
            if (brokerProxyHttpService != null) {
                brokerProxyHttpService.evictIp(dup.getIpAddress());
                if (dup.getVerifiedExitIp() != null) {
                    brokerProxyHttpService.evictIp(dup.getVerifiedExitIp());
                }
            }
        }
        if (removedCount > 0) {
            pyBrokerIpConfigRepository.flush();
            log.info("[IP-POOL] Deduplicated pool: removed {} duplicate/stale row(s), remaining {} unique IP(s): {}",
                    removedCount, uniqueIps.size(), uniqueIps);
        }

        Map<String, Object> summary = new LinkedHashMap<>();
        summary.put("removedCount", removedCount);
        summary.put("remainingPoolCount", uniqueIps.size());
        summary.put("uniqueIps", uniqueIps);
        return summary;
    }

    public List<String> getAllIpAddresses() {
        List<PyBrokerIpConfigEntity> uniqueConfigs = deduplicateConfigsForRead(
                pyBrokerIpConfigRepository.findAllByOrderByIdAsc());
        return uniqueConfigs.stream()
                .map(cfg -> {
                    if (cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()
                            && !cfg.getVerifiedExitIp().equals(cfg.getIpAddress())) {
                        return cfg.getVerifiedExitIp().trim();
                    }
                    if (cfg.getProxyPort() != null && cfg.getProxyPort() > 0
                            && cfg.getProxyUsername() != null && !cfg.getProxyUsername().isBlank()) {
                        return cfg.getIpAddress() + ":" + cfg.getProxyPort() + ":" + cfg.getProxyUsername();
                    }
                    return cfg.getIpAddress();
                })
                .collect(Collectors.toList());
    }

    public List<PyBrokerIpConfigEntity> getUniquePoolConfigs() {
        return deduplicateConfigsForRead(pyBrokerIpConfigRepository.findAllByOrderByIdAsc());
    }

    private List<PyBrokerIpConfigEntity> deduplicateConfigsForRead(List<PyBrokerIpConfigEntity> raw) {
        Map<String, PyBrokerIpConfigEntity> unique = new LinkedHashMap<>();
        for (PyBrokerIpConfigEntity cfg : raw) {
            String ip = cfg.getIpAddress() != null ? extractIpAddress(cfg.getIpAddress().trim()) : "";
            if (ip.isBlank() || IpPoolSanitizerRunner.isFakeOrLoopback(ip)) continue;
            String exit = effectiveExitIp(cfg);
            if (exit == null || exit.isBlank()) exit = ip;
            String key = poolGroupKey(cfg, exit);
            PyBrokerIpConfigEntity existing = unique.get(key);
            if (existing == null || scorePoolConfig(cfg) > scorePoolConfig(existing)) {
                unique.put(key, cfg);
            }
        }
        return new ArrayList<>(unique.values());
    }

    public ConsolidatedIpReport getConsolidatedIpReport() {
        List<PyBrokerIpConfigEntity> configs = deduplicateConfigsForRead(
                pyBrokerIpConfigRepository.findAllByOrderByIdAsc());
        ConsolidatedIpReport report = new ConsolidatedIpReport();
        List<IpReport> reportList = new ArrayList<>();

        List<AccountIpProjection> projections = pyBrokerAccountRepository.findAllRegisteredIpProjection();
        Map<String, List<AccountIpProjection>> grouped = projections.stream()
                .filter(p -> p.getBrokerRegisteredIp() != null && !isFakeDemoClientId(p.getClientId()))
                .collect(Collectors.groupingBy(p -> extractIpAddress(p.getBrokerRegisteredIp())));

        Map<Long, List<AccountIpProjection>> groupedByConfigId = new HashMap<>();
        Map<String, List<AccountIpProjection>> groupedByAllocExit = new HashMap<>();
        if (allocationRepository != null) {
            Map<String, AccountIpProjection> byClient = new HashMap<>();
            for (AccountIpProjection p : projections) {
                if (p.getClientId() != null && !isFakeDemoClientId(p.getClientId())) {
                    byClient.put(p.getClientId().trim().toUpperCase(), p);
                }
            }
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByActiveTrueOrderByBrokerTypeAscSequenceNumberAsc()) {
                if (alloc.getClientId() == null || isFakeDemoClientId(alloc.getClientId())) continue;
                AccountIpProjection p = byClient.get(alloc.getClientId().trim().toUpperCase());
                if (p != null) {
                    if (alloc.getProxyConfigId() != null) {
                        groupedByConfigId.computeIfAbsent(alloc.getProxyConfigId(), k -> new ArrayList<>()).add(p);
                    }
                    String exit = effectiveExitIp(alloc);
                    if (!exit.isBlank()) {
                        groupedByAllocExit.computeIfAbsent(exit, k -> new ArrayList<>()).add(p);
                    }
                }
            }
        }

        for (PyBrokerIpConfigEntity cfg : configs) {
            String exit = cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()
                    ? cfg.getVerifiedExitIp().trim()
                    : null;
            String effIp = effectiveExitIp(cfg);
            if (effIp.isBlank()) effIp = cfg.getIpAddress();

            // Union allocations + registered broker accounts cleanly (so multi-broker accounts on 200.97.177.140 all appear)
            Map<String, AccountIpProjection> mergedAccounts = new LinkedHashMap<>();
            for (AccountIpProjection p : groupedByConfigId.getOrDefault(cfg.getId(), List.of())) {
                if (p.getClientId() != null) {
                    mergedAccounts.putIfAbsent(p.getClientId().trim().toUpperCase() + "|" + p.getBrokerType(), p);
                }
            }
            for (AccountIpProjection p : groupedByAllocExit.getOrDefault(effIp, List.of())) {
                if (p.getClientId() != null) {
                    mergedAccounts.putIfAbsent(p.getClientId().trim().toUpperCase() + "|" + p.getBrokerType(), p);
                }
            }
            if (exit != null) {
                for (AccountIpProjection p : grouped.getOrDefault(exit, List.of())) {
                    if (p.getClientId() != null) {
                        mergedAccounts.putIfAbsent(p.getClientId().trim().toUpperCase() + "|" + p.getBrokerType(), p);
                    }
                }
            }
            if (cfg.getProxyPort() == null || cfg.getProxyPort() <= 0 || effIp.equals(cfg.getIpAddress())) {
                for (AccountIpProjection p : grouped.getOrDefault(cfg.getIpAddress(), List.of())) {
                    if (p.getClientId() != null) {
                        mergedAccounts.putIfAbsent(p.getClientId().trim().toUpperCase() + "|" + p.getBrokerType(), p);
                    }
                }
            }
            List<AccountIpProjection> accounts = new ArrayList<>(mergedAccounts.values());

            IpReport ipReport = new IpReport();
            String displayAddress = exit != null
                    ? exit
                    : cfg.getIpAddress();
            ipReport.setIpAddress(displayAddress);
            ipReport.setPortNo(cfg.getProxyPort() != null && cfg.getProxyPort() > 0 ? cfg.getProxyPort() : cfg.getPortNo());
            List<String> brokerTypes = accounts.stream().map(a -> a.getBrokerType().name())
                    .distinct().collect(Collectors.toList());
            ipReport.setBrokerTypes(brokerTypes);

            List<IpAccount> accountsReport = accounts.stream().map(a -> {
                IpAccount ad = new IpAccount();
                ad.setClientId(a.getClientId());
                ad.setBrokerType(a.getBrokerType().name());
                ad.setActive(a.getActive());
                ad.setIsOwn(a.getIsOwn());
                ad.setUserName(a.getUserName());
                return ad;
            }).collect(Collectors.toList());
            ipReport.setAccounts(accountsReport);
            reportList.add(ipReport);
        }

        report.setDetails(reportList);
        report.setTotalIpCount(reportList.size());
        long used = reportList.stream().filter(d -> d.getAccounts() != null && !d.getAccounts().isEmpty()).count();
        report.setUsedIpCount(used);
        report.setUnusedIpCount(reportList.size() - used);
        return report;
    }

    public List<IpHealthDto> checkIpsHealth(List<String> ips) {
        if (ips == null || ips.isEmpty()) return List.of();

        return ips.stream().map(ip -> {
            IpHealthDto dto = new IpHealthDto();
            dto.setIp(ip);
            try {
                String target = "http://" + ip + ":8082/api/smart/health";
                @SuppressWarnings("unchecked")
                var resp = restTemplate.getForObject(target, Map.class);
                if (resp != null && resp.get("status") != null) {
                    dto.setStatus(String.valueOf(resp.get("status")));
                    dto.setMessage(resp.get("message") != null ? String.valueOf(resp.get("message")) : null);
                    dto.setTimestamp(resp.get("timestamp") != null ? String.valueOf(resp.get("timestamp")) : null);
                } else {
                    dto.setStatus("DOWN");
                    dto.setMessage("Application is not responding");
                }
            } catch (Exception e) {
                dto.setStatus("DOWN");
                dto.setMessage(e.getMessage());
            }
            return dto;
        }).toList();
    }

    private static final class ParsedIpEntry {
        final String ip;
        final Integer portNo;
        final Integer proxyPort;
        final String proxyUser;
        final String proxyPass;
        final String proxyType;

        ParsedIpEntry(String ip, Integer portNo, Integer proxyPort, String proxyUser, String proxyPass, String proxyType) {
            this.ip = ip;
            this.portNo = portNo;
            this.proxyPort = proxyPort;
            this.proxyUser = proxyUser;
            this.proxyPass = proxyPass;
            this.proxyType = proxyType;
        }
    }

    private ParsedIpEntry parseIpEntry(String raw) {
        if (raw == null) return null;
        String trimmed = raw.trim();
        if (trimmed.isEmpty()) return null;

        if (trimmed.contains("://")) {
            try {
                java.net.URI uri = java.net.URI.create(trimmed);
                String host = uri.getHost();
                if (host != null && host.matches("^((25[0-5]|(2[0-4]|1\\d|[1-9]|)\\d)\\.?\\b){4}$")) {
                    int port = uri.getPort();
                    String scheme = uri.getScheme() != null ? uri.getScheme().toUpperCase() : "HTTP";
                    String pType = scheme.startsWith("SOCKS") ? "SOCKS" : "HTTP";
                    String user = null, pass = null;
                    if (uri.getUserInfo() != null && !uri.getUserInfo().isBlank()) {
                        int colonIdx = uri.getUserInfo().indexOf(':');
                        if (colonIdx >= 0) {
                            user = uri.getUserInfo().substring(0, colonIdx);
                            pass = uri.getUserInfo().substring(colonIdx + 1);
                        } else {
                            user = uri.getUserInfo();
                        }
                    }
                    return new ParsedIpEntry(host, 8082, port > 0 ? port : null, user, pass, pType);
                }
            } catch (Exception ignored) {
            }
        }

        String[] parts = trimmed.split(":");
        if (parts.length >= 4) {
            String host = extractIpAddress(parts[0]);
            if (host != null && !host.isBlank()) {
                Integer pPort = null;
                try {
                    pPort = Integer.parseInt(parts[1].trim());
                } catch (NumberFormatException ignored) {
                }
                String user = parts[2].trim();
                String pass = String.join(":", java.util.Arrays.copyOfRange(parts, 3, parts.length)).trim();
                return new ParsedIpEntry(host, 8082, pPort, user, pass, "HTTP");
            }
        }

        String ip = extractIpAddress(trimmed);
        if (ip == null || ip.isBlank()) return null;
        Integer providedPort = extractPortNumber(trimmed);
        if (isDefaultServerIp(ip)) {
            return new ParsedIpEntry(ip, providedPort != null ? providedPort : 8082, null, null, null, null);
        }
        if (providedPort != null && providedPort != 8082 && providedPort != 8083) {
            return new ParsedIpEntry(ip, 8082, providedPort, null, null, "HTTP");
        }
        return new ParsedIpEntry(ip, providedPort != null ? providedPort : 8082, null, null, null, null);
    }

    @Transactional
    public ApiResponse<List<String>> saveIpAddresses(List<String> ipAddresses) {
        if (ipAddresses == null || ipAddresses.isEmpty()) {
            return ApiResponse.error(400, "No IP addresses provided");
        }

        Set<String> seen = new LinkedHashSet<>();
        List<PyBrokerIpConfigEntity> toSaveOrUpdate = new ArrayList<>();
        for (String raw : ipAddresses) {
            ParsedIpEntry parsed = parseIpEntry(raw);
            if (parsed == null || parsed.ip == null || parsed.ip.isBlank()) continue;
            String dedupKey = (parsed.proxyPort != null && parsed.proxyPort > 0 && parsed.proxyUser != null && !parsed.proxyUser.isBlank())
                    ? (parsed.ip + "|" + parsed.proxyPort + "|" + parsed.proxyUser.trim())
                    : parsed.ip;
            if (!seen.add(dedupKey)) continue;

            List<PyBrokerIpConfigEntity> sameIpRows = new ArrayList<>(
                    pyBrokerIpConfigRepository.findAllByIpAddressOrderByIdAsc(parsed.ip));
            if (sameIpRows.isEmpty()) {
                sameIpRows.addAll(pyBrokerIpConfigRepository.findByVerifiedExitIp(parsed.ip));
            }
            PyBrokerIpConfigEntity matched = null;
            if (parsed.proxyPort != null && parsed.proxyPort > 0 && !isDefaultServerIp(parsed.ip)) {
                String pUser = parsed.proxyUser != null ? parsed.proxyUser.trim() : "";
                for (PyBrokerIpConfigEntity row : sameIpRows) {
                    String rowUser = row.getProxyUsername() != null ? row.getProxyUsername().trim() : "";
                    if (parsed.proxyPort.equals(row.getProxyPort()) && pUser.equals(rowUser)) {
                        matched = row;
                        break;
                    }
                }
                if (matched == null) {
                    for (PyBrokerIpConfigEntity row : sameIpRows) {
                        boolean rowHasPort = row.getProxyPort() != null && row.getProxyPort() > 0;
                        boolean rowHasUser = row.getProxyUsername() != null && !row.getProxyUsername().isBlank();
                        if ((!rowHasPort || !rowHasUser) && !toSaveOrUpdate.contains(row)) {
                            matched = row;
                            break;
                        }
                    }
                }
            } else if (!sameIpRows.isEmpty()) {
                matched = sameIpRows.get(0);
            }

            PyBrokerIpConfigEntity target;
            boolean dirty = false;
            if (matched != null) {
                target = matched;
                if (parsed.proxyPort != null && !isDefaultServerIp(parsed.ip)) {
                    target.setProxyPort(parsed.proxyPort);
                    if (parsed.proxyType != null) target.setProxyType(parsed.proxyType);
                    if (parsed.proxyUser != null && !parsed.proxyUser.isBlank()) target.setProxyUsername(parsed.proxyUser);
                    if (parsed.proxyPass != null && !parsed.proxyPass.isBlank()) target.setProxyPassword(parsed.proxyPass);
                    dirty = true;
                } else if (parsed.portNo != null && !parsed.portNo.equals(target.getPortNo())) {
                    target.setPortNo(parsed.portNo);
                    dirty = true;
                }
                if (Boolean.FALSE.equals(target.getEnabled())) {
                    target.setEnabled(Boolean.TRUE);
                    dirty = true;
                }
                if (!Boolean.TRUE.equals(target.getExclusiveIp())) {
                    target.setExclusiveIp(Boolean.TRUE);
                    dirty = true;
                }
            } else {
                target = new PyBrokerIpConfigEntity();
                target.setIpAddress(parsed.ip);
                target.setPortNo(parsed.portNo != null ? parsed.portNo : 8082);
                target.setEnabled(Boolean.TRUE);
                target.setExclusiveIp(Boolean.TRUE);
                if (parsed.proxyPort != null && !isDefaultServerIp(parsed.ip)) {
                    target.setProxyPort(parsed.proxyPort);
                    target.setProxyType(parsed.proxyType != null ? parsed.proxyType : "HTTP");
                    target.setProxyUsername(parsed.proxyUser);
                    target.setProxyPassword(parsed.proxyPass);
                }
                dirty = true;
            }
            if (dirty) {
                toSaveOrUpdate.add(target);
            }
        }

        if (toSaveOrUpdate.isEmpty()) {
            return ApiResponse.success("No changes to apply", List.of());
        }

        if (brokerProxyHttpService != null) {
            List<PyBrokerIpConfigEntity> proxyTargets = toSaveOrUpdate.stream()
                    .filter(t -> t.getProxyPort() != null && t.getProxyPort() > 0)
                    .toList();
            if (proxyTargets.size() == 1) {
                PyBrokerIpConfigEntity single = proxyTargets.get(0);
                try {
                    BrokerProxyHttpService.ProxyVerificationResult probe =
                            brokerProxyHttpService.probeProxyCompatibilityNoSave(single, BrokerType.PROFITMART, false);
                    applyProbeResultOnTransactionThread(single, probe);
                } catch (Exception ignored) {
                }
            } else if (proxyTargets.size() > 1) {
                int threads = Math.min(16, proxyTargets.size());
                java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(threads);
                try {
                    List<java.util.concurrent.CompletableFuture<Map.Entry<PyBrokerIpConfigEntity, BrokerProxyHttpService.ProxyVerificationResult>>> futures =
                            new ArrayList<>(proxyTargets.size());
                    for (PyBrokerIpConfigEntity t : proxyTargets) {
                        futures.add(java.util.concurrent.CompletableFuture.supplyAsync(() -> {
                            try {
                                return Map.entry(t, brokerProxyHttpService.probeProxyCompatibilityNoSave(t, BrokerType.PROFITMART, false));
                            } catch (Exception ex) {
                                return null;
                            }
                        }, pool));
                    }
                    for (var f : futures) {
                        try {
                            var entry = f.get(30, java.util.concurrent.TimeUnit.SECONDS);
                            if (entry != null && entry.getValue() != null) {
                                applyProbeResultOnTransactionThread(entry.getKey(), entry.getValue());
                            }
                        } catch (Exception ignored) {
                        }
                    }
                } finally {
                    pool.shutdownNow();
                }
            }
        }

        List<PyBrokerIpConfigEntity> saved = pyBrokerIpConfigRepository.saveAll(toSaveOrUpdate);
        deduplicateIpPool();
        if (brokerProxyHttpService != null) {
            for (PyBrokerIpConfigEntity s : saved) {
                brokerProxyHttpService.evictIp(s.getIpAddress());
            }
        }
        List<String> savedIps = saved.stream().map(e -> {
            String base = e.getIpAddress() + (e.getPortNo() != null ? ":" + e.getPortNo() : "");
            if (e.getVerifiedExitIp() != null && !e.getVerifiedExitIp().isBlank()
                    && !e.getVerifiedExitIp().equals(e.getIpAddress())) {
                return base + " -> Exit: " + e.getVerifiedExitIp();
            }
            return base;
        }).collect(Collectors.toList());
        return ApiResponse.success("Saved/Updated " + savedIps.size() + " IP(s)", savedIps);
    }

    private void applyProbeResultOnTransactionThread(
            PyBrokerIpConfigEntity target,
            BrokerProxyHttpService.ProxyVerificationResult probe) {
        if (target == null || probe == null) return;
        if (probe.verifiedExitIp() != null && !probe.verifiedExitIp().isBlank()) {
            target.setVerifiedExitIp(probe.verifiedExitIp());
            target.setWhitelistCompatible(probe.whitelistCompatible());
            target.setLastVerifiedAt(LocalDateTime.now());
            if (target.getId() != null) {
                syncExitIpPropagation(target.getId(), target.getIpAddress(), probe.verifiedExitIp(), probe.whitelistCompatible(), probe.message());
            }
        }
        target.setVerificationMessage(probe.message());
    }

    /**
     * Automatically re-probes configured proxies whose verification is missing or stale (> 20 min),
     * keeping verifiedExitIp, OkHttpClient cache, and linked brokerRegisteredIp up to date without manual clicks.
     */
    @Transactional
    public int autoVerifyStaleProxies() {
        if (brokerProxyHttpService == null) {
            return 0;
        }
        LocalDateTime cutoff = LocalDateTime.now().minusMinutes(20);
        List<PyBrokerIpConfigEntity> allProxies = pyBrokerIpConfigRepository.findAllByOrderByIdAsc().stream()
                .filter(c -> c.getProxyPort() != null && c.getProxyPort() > 0)
                .filter(c -> !Boolean.FALSE.equals(c.getEnabled()))
                .toList();

        List<PyBrokerIpConfigEntity> stale = allProxies.stream()
                .filter(c -> c.getVerifiedExitIp() == null || c.getVerifiedExitIp().isBlank()
                        || c.getLastVerifiedAt() == null || c.getLastVerifiedAt().isBefore(cutoff)
                        || Boolean.FALSE.equals(c.getWhitelistCompatible()))
                .toList();

        int updatedCount = 0;
        if (!stale.isEmpty()) {
            int threads = Math.min(16, stale.size());
            java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(threads);
            try {
                List<java.util.concurrent.CompletableFuture<Map.Entry<PyBrokerIpConfigEntity, BrokerProxyHttpService.ProxyVerificationResult>>> futures =
                        new ArrayList<>(stale.size());
                for (PyBrokerIpConfigEntity t : stale) {
                    futures.add(java.util.concurrent.CompletableFuture.supplyAsync(() -> {
                        try {
                            return Map.entry(t, brokerProxyHttpService.probeProxyCompatibilityNoSave(t, BrokerType.PROFITMART, false));
                        } catch (Exception ex) {
                            return null;
                        }
                    }, pool));
                }
                for (var f : futures) {
                    try {
                        var entry = f.get(30, java.util.concurrent.TimeUnit.SECONDS);
                        if (entry == null || entry.getValue() == null) continue;
                        PyBrokerIpConfigEntity cfg = entry.getKey();
                        BrokerProxyHttpService.ProxyVerificationResult res = entry.getValue();
                        String prevExit = cfg.getVerifiedExitIp() != null ? extractIpAddress(cfg.getVerifiedExitIp()) : "";
                        if (res.verifiedExitIp() != null && !res.verifiedExitIp().isBlank()) {
                            applyProbeResultOnTransactionThread(cfg, res);
                            pyBrokerIpConfigRepository.save(cfg);
                            if (!res.verifiedExitIp().equals(prevExit)) {
                                brokerProxyHttpService.evictIp(cfg.getIpAddress());
                            }
                            updatedCount++;
                        } else {
                            cfg.setWhitelistCompatible(false);
                            cfg.setVerificationMessage(res.message());
                            cfg.setLastVerifiedAt(LocalDateTime.now());
                            pyBrokerIpConfigRepository.save(cfg);
                        }
                    } catch (Exception ignored) {
                    }
                }
            } finally {
                pool.shutdownNow();
            }
        }

        if (updatedCount > 0) {
            reconcileExclusiveBrokerAllocations();
        }
        return updatedCount;
    }

    /**
     * Reconciles all active broker accounts & allocation records so every account of the same broker
     * has its own non-colliding exclusive proxy config & verified exit IP (prioritizing SUCCESS sessions
     * first so live working connections stay intact).
     */
    @Transactional
    public int reconcileExclusiveBrokerAllocations() {
        if (pyBrokerAccountRepository == null || pyBrokerIpConfigRepository == null) {
            return 0;
        }
        List<PyBrokerIpConfigEntity> pool = getOrderedPoolForAllocation();
        if (pool.isEmpty()) {
            return 0;
        }

        Map<Long, PyBrokerIpConfigEntity> cfgById = new LinkedHashMap<>();
        Set<String> proxiedIngressIpsWithDistinctExit = new HashSet<>();
        for (PyBrokerIpConfigEntity cfg : pool) {
            if (cfg.getId() != null) {
                cfgById.put(cfg.getId(), cfg);
            }
            if (cfg.getProxyPort() != null && cfg.getProxyPort() > 0
                    && cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()) {
                String ingress = extractIpAddress(cfg.getIpAddress());
                String exit = extractIpAddress(cfg.getVerifiedExitIp());
                if (!ingress.isBlank() && !exit.isBlank() && !ingress.equals(exit)) {
                    proxiedIngressIpsWithDistinctExit.add(ingress);
                }
            }
        }

        List<PyBrokerAccountEntity> allActive = pyBrokerAccountRepository.findByActive(Boolean.TRUE);
        if (allActive == null || allActive.isEmpty()) {
            return 0;
        }

        Map<BrokerType, List<PyBrokerAccountEntity>> byBroker = new LinkedHashMap<>();
        for (PyBrokerAccountEntity acc : allActive) {
            if (acc.getBrokerType() == null || acc.getClientId() == null || acc.getClientId().isBlank()) continue;
            if (isFakeDemoAccount(acc)) continue;
            byBroker.computeIfAbsent(acc.getBrokerType(), k -> new ArrayList<>()).add(acc);
        }

        int reconciled = 0;
        for (Map.Entry<BrokerType, List<PyBrokerAccountEntity>> entry : byBroker.entrySet()) {
            BrokerType broker = entry.getKey();
            List<PyBrokerAccountEntity> accounts = entry.getValue();
            // Keep currently SUCCESS sessions first, then chronological createdAt order so accounts keep stable IP priority
            accounts.sort((a, b) -> {
                int sa = "SUCCESS".equalsIgnoreCase(a.getLastLoginStatus()) ? 0 : 1;
                int sb = "SUCCESS".equalsIgnoreCase(b.getLastLoginStatus()) ? 0 : 1;
                if (sa != sb) return Integer.compare(sa, sb);
                if (a.getCreatedAt() != null && b.getCreatedAt() != null) {
                    int ca = a.getCreatedAt().compareTo(b.getCreatedAt());
                    if (ca != 0) return ca;
                }
                long ia = a.getId() != null ? a.getId() : Long.MAX_VALUE;
                long ib = b.getId() != null ? b.getId() : Long.MAX_VALUE;
                return Long.compare(ia, ib);
            });

            Map<String, PyBrokerIpAllocationEntity> allocByKey = new HashMap<>();
            if (allocationRepository != null) {
                for (PyBrokerIpAllocationEntity al : allocationRepository.findByBrokerTypeOrderBySequenceNumberAsc(broker)) {
                    if (al.getConnectionKey() != null) {
                        allocByKey.putIfAbsent(al.getConnectionKey().trim().toUpperCase(), al);
                    }
                }
            }

            Set<Long> usedConfigIds = new HashSet<>();
            Set<String> usedExitIps = new HashSet<>();

            for (PyBrokerAccountEntity acc : accounts) {
                String normKey = normalizeConnectionKey(broker, acc.getClientId());
                String curIp = acc.getBrokerRegisteredIp() != null ? extractIpAddress(acc.getBrokerRegisteredIp().trim()) : "";
                String pinnedIp = getPinnedStaticIpForClient(acc.getClientId());
                if (pinnedIp != null) {
                    PyBrokerIpConfigEntity pinnedCfg = pool.stream()
                            .filter(c -> pinnedIp.equals(effectiveExitIp(c)) || pinnedIp.equals(extractIpAddress(c.getIpAddress())))
                            .findFirst()
                            .orElseGet(() -> pyBrokerIpConfigRepository.findByIpAddress(pinnedIp).orElse(null));
                    if (pinnedCfg != null) {
                        if (pinnedCfg.getId() != null) usedConfigIds.add(pinnedCfg.getId());
                        usedExitIps.add(pinnedIp);
                        persistNewAllocationRecord(broker, normKey, acc.getClientId(), acc.getId(), pinnedCfg);
                        int port = pinnedCfg.getPortNo() != null ? pinnedCfg.getPortNo() : 8082;
                        String expectedReg = pinnedIp + ":" + port;
                        if (!expectedReg.equals(acc.getBrokerRegisteredIp())) {
                            acc.setBrokerRegisteredIp(expectedReg);
                            pyBrokerAccountRepository.save(acc);
                            reconciled++;
                            log.info("[IP-RECONCILE] Pinned {} ({}) -> {}", acc.getClientId(), broker, expectedReg);
                        }
                    } else {
                        usedExitIps.add(pinnedIp);
                    }
                    continue;
                }

                boolean curUnusable = curIp.isBlank()
                        || IpPoolSanitizerRunner.isFakeOrLoopback(curIp)
                        || proxiedIngressIpsWithDistinctExit.contains(curIp);
                boolean curCollides = !curUnusable && usedExitIps.contains(curIp);

                PyBrokerIpAllocationEntity existingAlloc = allocByKey.get(normKey);
                PyBrokerIpConfigEntity chosen = null;

                // 1. Keep account's existing non-colliding registered exit IP (for both SUCCESS and non-SUCCESS sessions)
                // so a saved/whitelisted broker IP is never silently moved back to an older allocation on boot.
                if (!curUnusable && !curCollides) {
                    for (PyBrokerIpConfigEntity cand : pool) {
                        String exit = effectiveExitIp(cand);
                        boolean configFree = cand.getId() == null || !usedConfigIds.contains(cand.getId());
                        boolean exitFree = !isExclusiveRequired(cand) || (!exit.isBlank() && !usedExitIps.contains(exit));
                        if (curIp.equals(exit) && configFree && exitFree) {
                            chosen = cand;
                            break;
                        }
                    }
                    // Even if the pool row is temporarily disabled/unprobed, never overwrite an explicit
                    // non-colliding public IPv4 with another broker IP on restart or 20-min auto-verify.
                    if (chosen == null && BrokerProxyHttpService.isPublicStaticIpv4(curIp)) {
                        usedExitIps.add(curIp);
                        continue;
                    }
                }

                // 2. Fall back to stored proxyConfigId allocation if current IP was blank/unusable/colliding
                if (chosen == null && existingAlloc != null && existingAlloc.getProxyConfigId() != null) {
                    PyBrokerIpConfigEntity cand = cfgById.get(existingAlloc.getProxyConfigId());
                    if (cand != null) {
                        String exit = effectiveExitIp(cand);
                        boolean configFree = cand.getId() == null || !usedConfigIds.contains(cand.getId());
                        boolean exitFree = !isExclusiveRequired(cand) || (!exit.isBlank() && !usedExitIps.contains(exit));
                        if (configFree && exitFree) {
                            chosen = cand;
                        }
                    }
                }

                // 3. Reassign onto first unused exclusive proxy exit IP for this broker
                if (chosen == null) {
                    for (PyBrokerIpConfigEntity cand : pool) {
                        String exit = effectiveExitIp(cand);
                        boolean configFree = cand.getId() == null || !usedConfigIds.contains(cand.getId());
                        boolean exitFree = !isExclusiveRequired(cand) || (!exit.isBlank() && !usedExitIps.contains(exit));
                        if (configFree && exitFree) {
                            chosen = cand;
                            break;
                        }
                    }
                }

                if (chosen != null) {
                    String exit = effectiveExitIp(chosen);
                    if (chosen.getId() != null) {
                        usedConfigIds.add(chosen.getId());
                    }
                    if (!exit.isBlank() && isExclusiveRequired(chosen)) {
                        usedExitIps.add(exit);
                    }
                    persistNewAllocationRecord(broker, normKey, acc.getClientId(), acc.getId(), chosen);
                    String expectedReg = exit + ":" + (chosen.getPortNo() != null ? chosen.getPortNo() : 8082);
                    if (!expectedReg.equals(acc.getBrokerRegisteredIp())) {
                        acc.setBrokerRegisteredIp(expectedReg);
                        pyBrokerAccountRepository.save(acc);
                        reconciled++;
                        log.info("[IP-RECONCILE] {} ({}) assigned proxyCfgId={} exitIp={}",
                                acc.getClientId(), broker, chosen.getId(), exit);
                    }
                }
            }
        }
        return reconciled;
    }
}
