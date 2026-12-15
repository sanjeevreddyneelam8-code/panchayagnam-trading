package com.py.ipconfig.service;

import com.py.common.enums.BrokerType;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.ipconfig.entity.PyBrokerIpAllocationEntity;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.repository.PyBrokerIpAllocationRepository;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import okhttp3.Authenticator;
import okhttp3.Credentials;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.Response;
import okhttp3.Route;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.net.InetSocketAddress;
import java.net.Proxy;
import java.net.URI;
import java.time.LocalDateTime;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;

/**
 * Shared HTTP proxy client cache and live outgoing IP + broker whitelist verification
 * used across all broker adapters (AngelOne, Motilal, ProfitMart/Noren) and IP Manager.
 */
@Service
public class BrokerProxyHttpService {

    private static final Logger log = LoggerFactory.getLogger(BrokerProxyHttpService.class);

    private static final List<String> IP_PROBE_URLS = List.of(
            "https://api.ipify.org",
            "https://checkip.amazonaws.com",
            "https://ifconfig.me/ip"
    );

    private static final ThreadLocal<ScopedProxyContext> PROXY_CONTEXT = new ThreadLocal<>();

    public record ScopedProxyContext(OkHttpClient client, String proxyIp, String exitIp, String clientId, boolean strictProxyRequired) {
        public ScopedProxyContext(OkHttpClient client, String proxyIp, String exitIp, String clientId) {
            this(client, proxyIp, exitIp, clientId, true);
        }
    }

    public record ProxyVerificationResult(
            String proxyIp,
            Integer proxyPort,
            String verifiedExitIp,
            boolean reachable,
            boolean publicIpv4,
            boolean symmetric,
            boolean httpProtocolCompatible,
            boolean whitelistCompatible,
            String brokerGateway,
            boolean brokerGatewayReachable,
            String message
    ) {
        public Map<String, Object> toMap() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("proxyIp", proxyIp);
            m.put("proxyPort", proxyPort);
            m.put("verifiedExitIp", verifiedExitIp);
            m.put("whitelistIp", verifiedExitIp != null ? verifiedExitIp : proxyIp);
            m.put("reachable", reachable);
            m.put("publicIpv4", publicIpv4);
            m.put("symmetric", symmetric);
            m.put("httpProtocolCompatible", httpProtocolCompatible);
            m.put("whitelistCompatible", whitelistCompatible);
            m.put("brokerGateway", brokerGateway);
            m.put("brokerGatewayReachable", brokerGatewayReachable);
            m.put("message", message);
            return m;
        }
    }

    @Autowired(required = false)
    private PyBrokerIpConfigRepository ipConfigRepository;

    @Autowired(required = false)
    private PyBrokerAccountRepository brokerAccountRepository;

    @Autowired(required = false)
    private PyBrokerIpAllocationRepository allocationRepository;

    @Value("${server.outbound-ip:200.97.177.140}")
    private String fixedServerIp;

    private final ConcurrentHashMap<String, OkHttpClient> perIpProxyClients = new ConcurrentHashMap<>();

    public static OkHttpClient currentScopedClient() {
        ScopedProxyContext ctx = PROXY_CONTEXT.get();
        return ctx != null ? ctx.client() : null;
    }

    public static String currentScopedExitIp() {
        ScopedProxyContext ctx = PROXY_CONTEXT.get();
        return ctx != null ? ctx.exitIp() : null;
    }

    public static boolean isStrictProxyActiveInCurrentScope() {
        ScopedProxyContext ctx = PROXY_CONTEXT.get();
        return ctx != null && ctx.strictProxyRequired();
    }

    public static OkHttpClient requireHttpClient(OkHttpClient directFallback, String brokerLabel) {
        OkHttpClient scoped = currentScopedClient();
        if (scoped != null) {
            return scoped;
        }
        if (isStrictProxyActiveInCurrentScope()) {
            throw new IllegalStateException("Strict dedicated proxy is required for " + brokerLabel
                    + " — blocked fallback to fixed VPS IP.");
        }
        return directFallback;
    }

    public static ScopedProxyContext currentContext() {
        return PROXY_CONTEXT.get();
    }

    public boolean isFixedServerIp(String ip) {
        if (ip == null || ip.isBlank()) return true;
        String clean = normalizeIp(ip);
        String serverClean = (fixedServerIp != null && !fixedServerIp.isBlank())
                ? normalizeIp(fixedServerIp)
                : IpPoolSanitizerRunner.PRIMARY_MULTI_BROKER_IP;
        return clean.equals(serverClean) || IpPoolSanitizerRunner.PRIMARY_MULTI_BROKER_IP.equals(clean);
    }

    public String getFixedServerIp() {
        return (fixedServerIp != null && !fixedServerIp.isBlank())
                ? normalizeIp(fixedServerIp)
                : IpPoolSanitizerRunner.PRIMARY_MULTI_BROKER_IP;
    }

    public static String normalizeIp(String rawIp) {
        if (rawIp == null) return "";
        String trimmed = rawIp.trim();
        if (trimmed.contains("://")) {
            try {
                URI uri = URI.create(trimmed);
                if (uri.getHost() != null && !uri.getHost().isBlank()) {
                    return uri.getHost().trim();
                }
            } catch (Exception ignored) {
            }
        }
        int firstColon = trimmed.indexOf(':');
        int lastColon = trimmed.lastIndexOf(':');
        if (firstColon > 0 && firstColon == lastColon) {
            return trimmed.substring(0, firstColon).trim();
        }
        return trimmed;
    }

    public void evictAll() {
        perIpProxyClients.clear();
    }

    public void evictIp(String rawIp) {
        String ip = normalizeIp(rawIp);
        if (!ip.isBlank()) {
            perIpProxyClients.remove(ip);
            if (ipConfigRepository != null) {
                for (PyBrokerIpConfigEntity cfg : ipConfigRepository.findAllByIpAddressOrderByIdAsc(ip)) {
                    if (cfg.getId() != null) perIpProxyClients.remove("CFG#" + cfg.getId());
                    if (cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()) {
                        perIpProxyClients.remove(normalizeIp(cfg.getVerifiedExitIp()));
                    }
                }
                for (PyBrokerIpConfigEntity cfg : ipConfigRepository.findByVerifiedExitIp(ip)) {
                    if (cfg.getId() != null) perIpProxyClients.remove("CFG#" + cfg.getId());
                    if (cfg.getIpAddress() != null && !cfg.getIpAddress().isBlank()) {
                        perIpProxyClients.remove(normalizeIp(cfg.getIpAddress()));
                    }
                }
            }
        }
    }

    /**
     * Resolves a proxy config by its unique verified outgoing exit IP FIRST (e.g. 151.247.89.232),
     * or by its connection IP (e.g. 62.93.164.201).
     */
    public PyBrokerIpConfigEntity resolveProxyConfigByIpOrExitIp(String rawIp) {
        if (rawIp == null || rawIp.isBlank() || ipConfigRepository == null) {
            return null;
        }
        String ip = normalizeIp(rawIp);
        if (ip.isBlank() || isFixedServerIp(ip)) {
            return null;
        }
        PyBrokerIpConfigEntity byExit = ipConfigRepository.findFirstByVerifiedExitIpOrderByIdAsc(ip).orElse(null);
        if (byExit != null && byExit.getProxyPort() != null && byExit.getProxyPort() > 0
                && !Boolean.FALSE.equals(byExit.getEnabled())) {
            return byExit;
        }
        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByVerifiedExitIpAndActiveTrue(ip)) {
                if (alloc.getProxyConfigId() != null) {
                    PyBrokerIpConfigEntity byId = ipConfigRepository.findById(alloc.getProxyConfigId()).orElse(null);
                    if (byId != null && byId.getProxyPort() != null && byId.getProxyPort() > 0
                            && !Boolean.FALSE.equals(byId.getEnabled())) {
                        return byId;
                    }
                }
                if (alloc.getProxyIp() != null && !alloc.getProxyIp().isBlank()) {
                    PyBrokerIpConfigEntity allocCfg = ipConfigRepository
                            .findByIpAddress(normalizeIp(alloc.getProxyIp())).orElse(null);
                    if (allocCfg != null && allocCfg.getProxyPort() != null && allocCfg.getProxyPort() > 0) {
                        return allocCfg;
                    }
                }
            }
        }
        for (PyBrokerIpConfigEntity byIngress : ipConfigRepository.findAllByIpAddressOrderByIdAsc(ip)) {
            if (byIngress.getProxyPort() != null && byIngress.getProxyPort() > 0
                    && !Boolean.FALSE.equals(byIngress.getEnabled())) {
                return byIngress;
            }
        }
        return null;
    }

    private PyBrokerIpConfigEntity resolveConfigForClient(String clientId) {
        if (clientId == null || clientId.isBlank() || ipConfigRepository == null) {
            return null;
        }
        String cleanId = clientId.trim();
        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByActiveTrueOrderByBrokerTypeAscSequenceNumberAsc()) {
                if (cleanId.equalsIgnoreCase(alloc.getClientId()) || cleanId.equalsIgnoreCase(alloc.getConnectionKey())) {
                    if (alloc.getProxyConfigId() != null) {
                        PyBrokerIpConfigEntity byId = ipConfigRepository.findById(alloc.getProxyConfigId()).orElse(null);
                        if (byId != null && byId.getProxyPort() != null && byId.getProxyPort() > 0
                                && !Boolean.FALSE.equals(byId.getEnabled())) {
                            return byId;
                        }
                    }
                    String target = alloc.getVerifiedExitIp() != null && !alloc.getVerifiedExitIp().isBlank()
                            ? alloc.getVerifiedExitIp()
                            : alloc.getProxyIp();
                    if (target != null && !target.isBlank()) {
                        return resolveProxyConfigByIpOrExitIp(target);
                    }
                }
            }
        }
        String assignedIp = resolveAssignedIpForAccount(cleanId);
        if (assignedIp != null && !assignedIp.isBlank() && !isFixedServerIp(assignedIp)) {
            return resolveProxyConfigByIpOrExitIp(assignedIp);
        }
        return null;
    }

    public OkHttpClient getOrBuildClientForConfig(PyBrokerIpConfigEntity cfg) {
        if (cfg == null || cfg.getProxyPort() == null || cfg.getProxyPort() <= 0
                || Boolean.FALSE.equals(cfg.getEnabled())) {
            return null;
        }
        String cacheKey = cfg.getId() != null
                ? ("CFG#" + cfg.getId())
                : (normalizeIp(cfg.getIpAddress()) + ":" + cfg.getProxyPort() + ":"
                        + (cfg.getProxyUsername() != null ? cfg.getProxyUsername().trim() : ""));
        OkHttpClient cached = perIpProxyClients.get(cacheKey);
        if (cached != null) {
            return cached;
        }
        OkHttpClient built = buildClientForConfig(cfg);
        if (built != null) {
            perIpProxyClients.put(cacheKey, built);
            if (cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank()) {
                perIpProxyClients.put(normalizeIp(cfg.getVerifiedExitIp()), built);
            }
        }
        return built;
    }

    public OkHttpClient getOrBuildClientForIp(String rawIp) {
        if (rawIp == null || rawIp.isBlank() || ipConfigRepository == null) {
            return null;
        }
        String ip = normalizeIp(rawIp);
        if (ip.isBlank() || isFixedServerIp(ip)) {
            return null;
        }
        PyBrokerIpConfigEntity cfg = resolveProxyConfigByIpOrExitIp(ip);
        if (cfg == null) {
            return null;
        }
        return getOrBuildClientForConfig(cfg);
    }

    public OkHttpClient resolveClientForAccount(String clientId) {
        if (clientId == null || clientId.isBlank()) {
            return null;
        }
        PyBrokerIpConfigEntity cfg = resolveConfigForClient(clientId);
        if (cfg != null) {
            return getOrBuildClientForConfig(cfg);
        }
        String assignedIp = resolveAssignedIpForAccount(clientId);
        if (assignedIp == null || assignedIp.isBlank() || isFixedServerIp(assignedIp)) {
            return null;
        }
        return getOrBuildClientForIp(assignedIp);
    }

    public String resolveAssignedIpForAccount(String clientId) {
        if (clientId == null || clientId.isBlank()) {
            return null;
        }
        String cleanId = clientId.trim();
        if (brokerAccountRepository != null) {
            PyBrokerAccountEntity acc = brokerAccountRepository.findByClientIdIgnoreCase(cleanId).orElse(null);
            if (acc != null && acc.getBrokerRegisteredIp() != null && !acc.getBrokerRegisteredIp().isBlank()) {
                return normalizeIp(acc.getBrokerRegisteredIp());
            }
        }
        if (allocationRepository != null) {
            for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByActiveTrueOrderByBrokerTypeAscSequenceNumberAsc()) {
                if (cleanId.equalsIgnoreCase(alloc.getClientId()) || cleanId.equalsIgnoreCase(alloc.getConnectionKey())) {
                    return normalizeIp(alloc.getProxyIp());
                }
            }
        }
        return null;
    }

    /**
     * Returns true when the account/baseUrl explicitly maps to a non-Hostinger proxy/static IP
     * and therefore MUST NOT fall back to the direct Hostinger VPS IP (200.97.177.140).
     */
    public boolean isProxyRequiredForTarget(String baseUrl, String clientId) {
        String candidateIp = resolveAssignedIpForAccount(clientId);
        if ((candidateIp == null || candidateIp.isBlank()) && baseUrl != null && !baseUrl.isBlank()) {
            String host = normalizeIp(baseUrl);
            if (!host.isBlank() && !host.equals("127.0.0.1") && !host.equalsIgnoreCase("localhost")) {
                candidateIp = host;
            }
        }
        if (candidateIp == null || candidateIp.isBlank() || isFixedServerIp(candidateIp)
                || "127.0.0.1".equals(candidateIp) || "localhost".equalsIgnoreCase(candidateIp)) {
            return false;
        }
        // Any active proxy row (matched by ingress IP or verified exit IP) or non-Hostinger IP assigned to the account requires proxy routing
        return resolveProxyConfigByIpOrExitIp(candidateIp) != null
                || (ipConfigRepository != null && ipConfigRepository.findByIpAddress(candidateIp).isPresent());
    }

    public OkHttpClient buildClientForConfig(PyBrokerIpConfigEntity cfg) {
        if (cfg == null || cfg.getIpAddress() == null || cfg.getIpAddress().isBlank()
                || cfg.getProxyPort() == null || cfg.getProxyPort() <= 0) {
            return null;
        }
        String ip = normalizeIp(cfg.getIpAddress());
        Proxy.Type proxyType = (cfg.getProxyType() != null && cfg.getProxyType().toUpperCase().startsWith("SOCKS"))
                ? Proxy.Type.SOCKS
                : Proxy.Type.HTTP;
        OkHttpClient.Builder builder = new OkHttpClient.Builder()
                .connectTimeout(25, TimeUnit.SECONDS)
                .readTimeout(30, TimeUnit.SECONDS)
                .writeTimeout(20, TimeUnit.SECONDS)
                .retryOnConnectionFailure(true)
                .proxy(new Proxy(proxyType, new InetSocketAddress(ip, cfg.getProxyPort())));

        String user = cfg.getProxyUsername();
        String pass = cfg.getProxyPassword();
        if (user != null && !user.isBlank() && pass != null && proxyType == Proxy.Type.HTTP) {
            final String credential = Credentials.basic(user.trim(), pass);
            builder.proxyAuthenticator(new Authenticator() {
                @Override
                public Request authenticate(Route route, Response response) {
                    if (response.request().header("Proxy-Authorization") != null) {
                        return null;
                    }
                    return response.request().newBuilder()
                            .header("Proxy-Authorization", credential)
                            .build();
                }
            });
        }
        return builder.build();
    }

    public ScopedProxyContext resolveContext(String baseUrl, String clientId) {
        String candidateIp = resolveAssignedIpForAccount(clientId);
        if ((candidateIp == null || candidateIp.isBlank()) && baseUrl != null && !baseUrl.isBlank()) {
            String host = normalizeIp(baseUrl);
            if (!host.isBlank() && !host.equals("127.0.0.1") && !host.equalsIgnoreCase("localhost")) {
                candidateIp = host;
            }
        }
        if (candidateIp == null || candidateIp.isBlank() || isFixedServerIp(candidateIp)) {
            return null;
        }
        PyBrokerIpConfigEntity cfg = resolveConfigForClient(clientId);
        if (cfg == null) {
            cfg = resolveProxyConfigByIpOrExitIp(candidateIp);
        }
        OkHttpClient client = cfg != null ? getOrBuildClientForConfig(cfg) : null;
        if (client == null) {
            boolean wasProxyAllocation = false;
            if (allocationRepository != null) {
                for (PyBrokerIpAllocationEntity alloc : allocationRepository.findByActiveTrueOrderByBrokerTypeAscSequenceNumberAsc()) {
                    boolean matchesClient = clientId != null && !clientId.isBlank()
                            && (clientId.trim().equalsIgnoreCase(alloc.getClientId())
                            || clientId.trim().equalsIgnoreCase(alloc.getConnectionKey()));
                    boolean matchesIp = candidateIp.equals(normalizeIp(alloc.getProxyIp()))
                            || candidateIp.equals(normalizeIp(alloc.getVerifiedExitIp()));
                    if ((matchesClient || matchesIp) && alloc.getProxyPort() != null && alloc.getProxyPort() > 0) {
                        wasProxyAllocation = true;
                        break;
                    }
                }
            }
            if ((cfg != null && cfg.getProxyPort() != null && cfg.getProxyPort() > 0) || wasProxyAllocation) {
                throw new IllegalStateException("Assigned static proxy " + candidateIp
                        + " is unavailable or disabled; blocked unintended direct connection through Hostinger IP "
                        + getFixedServerIp());
            }
            return null;
        }
        String proxyIp = cfg != null ? normalizeIp(cfg.getIpAddress()) : candidateIp;
        String exitIp = (cfg != null && cfg.getVerifiedExitIp() != null && !cfg.getVerifiedExitIp().isBlank())
                ? normalizeIp(cfg.getVerifiedExitIp())
                : proxyIp;
        return new ScopedProxyContext(client, proxyIp, exitIp, clientId, true);
    }

    public <T> T runWithProxyContext(String baseUrl, String clientId, Supplier<T> action) {
        ScopedProxyContext previous = PROXY_CONTEXT.get();
        ScopedProxyContext resolved = resolveContext(baseUrl, clientId);
        if (resolved == null) {
            return action.get();
        }
        PROXY_CONTEXT.set(resolved);
        try {
            return action.get();
        } finally {
            if (previous != null) {
                PROXY_CONTEXT.set(previous);
            } else {
                PROXY_CONTEXT.remove();
            }
        }
    }

    public <T> T runWithExplicitContext(ScopedProxyContext ctx, Supplier<T> action) {
        if (ctx == null) {
            return action.get();
        }
        ScopedProxyContext previous = PROXY_CONTEXT.get();
        PROXY_CONTEXT.set(ctx);
        try {
            return action.get();
        } finally {
            if (previous != null) {
                PROXY_CONTEXT.set(previous);
            } else {
                PROXY_CONTEXT.remove();
            }
        }
    }

    public String probeProxyIp(String rawIp) {
        if (rawIp == null || rawIp.isBlank()) {
            return null;
        }
        String norm = normalizeIp(rawIp);
        if (isFixedServerIp(norm)) {
            return norm;
        }
        OkHttpClient client = getOrBuildClientForIp(norm);
        if (client == null) {
            return null;
        }
        return probeExitIp(client);
    }

    /**
     * Probes the actual live outbound IPv4 used right now for a given client account's proxy context.
     */
    public String probeLiveExitIpForClient(String baseUrl, String clientId) {
        try {
            ScopedProxyContext ctx = resolveContext(baseUrl, clientId);
            if (ctx != null && ctx.client() != null) {
                return probeExitIp(ctx.client());
            }
            OkHttpClient client = resolveClientForAccount(clientId);
            if (client != null) {
                return probeExitIp(client);
            }
        } catch (Exception e) {
            log.warn("[PROXY-PROBE] Live outbound probe failed for clientId={}: {}", clientId, e.getMessage());
        }
        return null;
    }

    public ProxyVerificationResult verifyProxyAndCompatibility(PyBrokerIpConfigEntity cfg, BrokerType brokerType) {
        return verifyProxyAndCompatibility(cfg, brokerType, false);
    }

    public ProxyVerificationResult verifyProxyAndCompatibility(
            PyBrokerIpConfigEntity cfg,
            BrokerType brokerType,
            boolean checkBrokerEndpoint) {
        ProxyVerificationResult result = probeProxyCompatibilityNoSave(cfg, brokerType, checkBrokerEndpoint);
        if (cfg != null && cfg.getIpAddress() != null && !cfg.getIpAddress().isBlank()) {
            persistVerificationMetadata(cfg, result.verifiedExitIp(), result.whitelistCompatible(), result.message());
        }
        return result;
    }

    /**
     * Thread-safe pure network probe for proxy exit IP and broker whitelist compatibility.
     * Does not mutate the entity or touch the database repository.
     */
    public ProxyVerificationResult probeProxyCompatibilityNoSave(
            PyBrokerIpConfigEntity cfg,
            BrokerType brokerType,
            boolean checkBrokerEndpoint) {
        if (cfg == null || cfg.getIpAddress() == null || cfg.getIpAddress().isBlank()) {
            return new ProxyVerificationResult(null, null, null, false, false, false, false, false,
                    brokerGatewayUrl(brokerType), false, "Missing IP configuration");
        }
        String ip = normalizeIp(cfg.getIpAddress());
        Integer port = cfg.getProxyPort();
        String gateway = brokerGatewayUrl(brokerType);

        // Fixed server IP (direct outbound without proxy port)
        if (isFixedServerIp(ip) && (port == null || port <= 0)) {
            boolean publicIpv4 = isPublicStaticIpv4(ip);
            String msg = "Server outbound IP " + ip + " (direct mode, no proxy credentials required)";
            return new ProxyVerificationResult(ip, null, ip, true, publicIpv4, true, true, publicIpv4,
                    gateway, false, msg);
        }

        if (port == null || port <= 0) {
            boolean publicIpv4 = isPublicStaticIpv4(ip);
            String msg = publicIpv4
                    ? "Direct static IPv4 " + ip + " (no HTTP proxy port configured)"
                    : "IP " + ip + " is not a public static IPv4";
            return new ProxyVerificationResult(ip, null, ip, true, publicIpv4, true, false, publicIpv4,
                    gateway, false, msg);
        }

        boolean isSocks = cfg.getProxyType() != null && cfg.getProxyType().toUpperCase().startsWith("SOCKS");
        boolean hasAuth = cfg.getProxyUsername() != null && !cfg.getProxyUsername().isBlank();
        boolean httpProtocolCompatible = !(isSocks && hasAuth);

        OkHttpClient client = buildClientForConfig(cfg);
        String probedExitIp = probeExitIp(client);
        boolean reachable = probedExitIp != null && !probedExitIp.isBlank();
        boolean publicIpv4 = reachable && isPublicStaticIpv4(probedExitIp);
        boolean symmetric = reachable && probedExitIp.equals(ip);

        boolean gatewayReachable = false;
        if (reachable && checkBrokerEndpoint && gateway != null && !gateway.isBlank()) {
            gatewayReachable = probeEndpointReachable(client, gateway);
        }

        boolean whitelistCompatible = reachable && publicIpv4 && httpProtocolCompatible;
        String msg;
        if (!reachable) {
            msg = "Live outgoing IP probe failed for proxy " + ip + ":" + port
                    + " (check host, port, username/password, or proxy connectivity)";
        } else if (!publicIpv4) {
            msg = "Proxy returned non-public exit IP (" + probedExitIp + "), which is incompatible with broker static IP whitelisting.";
        } else if (!httpProtocolCompatible) {
            msg = "SOCKS5 with username/password is incompatible with per-client isolation; switch Proxy Type to HTTP / HTTPS. Probed exit IP: " + probedExitIp;
        } else if (symmetric) {
            msg = "Verified outgoing IP " + probedExitIp + " matches proxy IP — compatible with broker API whitelist.";
        } else {
            msg = "Verified outgoing IP is " + probedExitIp + " (differs from proxy connection IP " + ip
                    + "). Whitelist " + probedExitIp + " in broker portal.";
        }

        return new ProxyVerificationResult(
                ip,
                port,
                probedExitIp,
                reachable,
                publicIpv4,
                symmetric,
                httpProtocolCompatible,
                whitelistCompatible,
                gateway,
                gatewayReachable,
                msg
        );
    }

    private void persistVerificationMetadata(PyBrokerIpConfigEntity cfg, String exitIp, boolean compatible, String msg) {
        cfg.setVerifiedExitIp(exitIp);
        cfg.setWhitelistCompatible(compatible);
        cfg.setVerificationMessage(msg != null && msg.length() > 490 ? msg.substring(0, 490) : msg);
        cfg.setLastVerifiedAt(LocalDateTime.now());
        if (ipConfigRepository != null && cfg.getId() != null) {
            ipConfigRepository.save(cfg);
        }
    }

    protected String probeExitIp(OkHttpClient client) {
        if (client == null) return null;
        for (String url : IP_PROBE_URLS) {
            String probed = executeIpProbe(client, url);
            if (probed != null && probed.matches("^\\d{1,3}(\\.\\d{1,3}){3}$")) {
                return probed;
            }
        }
        return null;
    }

    protected String executeIpProbe(OkHttpClient client, String url) {
        try {
            Request req = new Request.Builder()
                    .url(url)
                    .get()
                    .build();
            try (Response resp = client.newCall(req).execute()) {
                if (resp.isSuccessful() && resp.body() != null) {
                    String candidate = resp.body().string().trim();
                    if (candidate.matches("^\\d{1,3}(\\.\\d{1,3}){3}$")) {
                        return candidate;
                    }
                }
            }
        } catch (Exception e) {
            log.warn("[PROXY-PROBE] Probe failed for {}: {}", url, e.getMessage());
        }
        return null;
    }

    protected boolean probeEndpointReachable(OkHttpClient client, String url) {
        if (client == null || url == null || url.isBlank()) return false;
        try {
            Request req = new Request.Builder()
                    .url(url)
                    .head()
                    .build();
            try (Response resp = client.newCall(req).execute()) {
                return resp.code() < 500;
            }
        } catch (Exception e) {
            log.debug("[PROXY-PROBE] Gateway reachability check for {} returned: {}", url, e.getMessage());
            return false;
        }
    }

    public static String brokerGatewayUrl(BrokerType brokerType) {
        if (brokerType == null) return "https://apiconnect.angelone.in";
        return switch (brokerType) {
            case ANGELONE -> "https://apiconnect.angelone.in";
            case MOTILAL -> "https://openapi.motilaloswal.com";
            case PROFITMART -> "https://profitmax.profitmart.in/NorenWClientTP";
            case SHOONYA -> "https://api.shoonya.com/NorenWClientTP";
            case FLATTRADE -> "https://piconnect.flattrade.in/PiConnectTP";
            case ZERODHA -> "https://api.kite.trade";
            case UPSTOX -> "https://api.upstox.com";
            case DHAN -> "https://api.dhan.co";
            default -> "";
        };
    }

    public static boolean isPublicStaticIpv4(String ip) {
        if (ip == null || !ip.matches("^((25[0-5]|(2[0-4]|1\\d|[1-9]|)\\d)\\.?\\b){4}$")) {
            return false;
        }
        if ("0.0.0.0".equals(ip) || "255.255.255.255".equals(ip)) return false;
        String[] parts = ip.split("\\.");
        int a = Integer.parseInt(parts[0]);
        int b = Integer.parseInt(parts[1]);
        if (a == 127 || a == 10 || a == 0) return false;
        if (a == 172 && b >= 16 && b <= 31) return false;
        if (a == 192 && b == 168) return false;
        if (a == 169 && b == 254) return false;
        return true;
    }
}
