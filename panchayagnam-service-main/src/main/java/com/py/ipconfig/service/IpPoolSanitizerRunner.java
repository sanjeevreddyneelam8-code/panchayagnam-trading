package com.py.ipconfig.service;

import com.py.common.enums.BrokerType;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyCopyTradingChildAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyCopyTradingChildAccountRepository;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Ensures the Multi-Broker Static IP Pool contains real VPS/broker IPs
 * (200.97.177.140 primary for Angel One / Motilal / etc., and 62.93.164.201 for Profit Mart)
 * and strips legacy/fake sample IPs (13.235.14.89, 103.159.214.x, 178.214.x, 74.220.x)
 * from both the pool and existing broker account records.
 */
@Component
public class IpPoolSanitizerRunner implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(IpPoolSanitizerRunner.class);

    public static final String PRIMARY_MULTI_BROKER_IP = "200.97.177.140";
    public static final String PROFITMART_STATIC_IP = "62.93.164.201";

    private static final Set<String> FAKE_POOL_IPS = Set.of(
            "13.235.14.89",
            "103.159.214.88",
            "103.159.214.89",
            "178.214.212.207",
            "74.220.52.132"
    );

    @Autowired
    private PyBrokerIpConfigRepository ipConfigRepository;

    @Autowired
    private PyBrokerAccountRepository brokerAccountRepository;

    @Autowired(required = false)
    private PyCopyTradingChildAccountRepository childAccountRepository;

    @Autowired(required = false)
    private PyBrokerIpConfigService ipConfigService;

    @Autowired(required = false)
    private BrokerProxyHttpService brokerProxyHttpService;

    @Autowired(required = false)
    private Environment environment;

    @Autowired(required = false)
    private org.springframework.jdbc.core.JdbcTemplate jdbcTemplate;

    @Autowired(required = false)
    private org.springframework.transaction.PlatformTransactionManager transactionManager;

    @Override
    public void run(ApplicationArguments args) {
        boolean isH2 = environment != null && List.of(environment.getActiveProfiles()).contains("h2");
        if (isH2) {
            return;
        }

        // Run DDL outside JPA transaction so Postgres never aborts the main transaction
        dropLegacyUniqueIpConstraint();

        if (transactionManager != null) {
            new org.springframework.transaction.support.TransactionTemplate(transactionManager)
                    .executeWithoutResult(status -> sanitizePoolInTransaction());
        } else {
            sanitizePoolInTransaction();
        }
    }

    protected void sanitizePoolInTransaction() {

        // 1. Remove all fake sample IPs (and local loopback in prod) from py_broker_ip_config
        List<PyBrokerIpConfigEntity> allConfigs = ipConfigRepository.findAllByOrderByIdAsc();
        for (PyBrokerIpConfigEntity cfg : allConfigs) {
            String raw = cfg.getIpAddress() != null ? cfg.getIpAddress().split(":")[0].trim() : "";
            if (isFakeOrLoopback(raw)) {
                ipConfigRepository.delete(cfg);
                log.info("[IP-POOL] Removed fake/legacy IP from pool: {}", raw);
            }
        }
        ipConfigRepository.flush();

        // 2. Ensure real multi-broker pool IPs exist, and drop unproxied shadow rows sharing a proxied gateway IP
        ensurePoolIp(PRIMARY_MULTI_BROKER_IP);
        List<PyBrokerIpConfigEntity> gatewayRows = ipConfigRepository.findAllByIpAddressOrderByIdAsc(PROFITMART_STATIC_IP);
        boolean hasProxiedGatewayRow = gatewayRows.stream()
                .anyMatch(c -> c.getProxyPort() != null && c.getProxyPort() > 0);
        if (hasProxiedGatewayRow) {
            for (PyBrokerIpConfigEntity gw : gatewayRows) {
                if (gw.getProxyPort() == null || gw.getProxyPort() <= 0) {
                    ipConfigRepository.delete(gw);
                    log.info("[IP-POOL] Removed unproxied shadow gateway row id={} ({})", gw.getId(), PROFITMART_STATIC_IP);
                }
            }
            ipConfigRepository.flush();
        } else {
            ensurePoolIp(PROFITMART_STATIC_IP);
        }

        // 2b. Verify configured proxies (e.g. 62.93.164.201:50101 -> exit IP 151.247.89.232) if exit IP isn't verified yet
        if (brokerProxyHttpService != null) {
            for (PyBrokerIpConfigEntity cfg : ipConfigRepository.findAllByOrderByIdAsc()) {
                if (cfg.getProxyPort() != null && cfg.getProxyPort() > 0
                        && !Boolean.FALSE.equals(cfg.getEnabled())
                        && (cfg.getVerifiedExitIp() == null || cfg.getVerifiedExitIp().isBlank())) {
                    var res = brokerProxyHttpService.verifyProxyAndCompatibility(cfg, BrokerType.PROFITMART, false);
                    if (res.verifiedExitIp() != null && ipConfigService != null) {
                        ipConfigService.syncExitIpPropagation(cfg.getId(), cfg.getIpAddress(), res.verifiedExitIp(), res.whitelistCompatible(), res.message());
                    }
                }
            }
        }

        // Keep account brokerRegisteredIp aligned with the proxy's verified exit IP (never expose shared NAT ingress IP)
        for (PyBrokerAccountEntity acc : brokerAccountRepository.findAll()) {
            String curIp = acc.getBrokerRegisteredIp() != null ? acc.getBrokerRegisteredIp().split(":")[0].trim() : "";
            if (!curIp.isBlank() && brokerProxyHttpService != null) {
                PyBrokerIpConfigEntity resolvedProxy = brokerProxyHttpService.resolveProxyConfigByIpOrExitIp(curIp);
                if (resolvedProxy != null && resolvedProxy.getVerifiedExitIp() != null && !resolvedProxy.getVerifiedExitIp().isBlank()) {
                    String exitIp = resolvedProxy.getVerifiedExitIp().split(":")[0].trim();
                    if (curIp.equals(resolvedProxy.getIpAddress()) && !exitIp.equals(curIp)) {
                        acc.setBrokerRegisteredIp(exitIp + ":8082");
                        brokerAccountRepository.save(acc);
                        log.info("[IP-POOL] Rebound {} from gateway IP {} to verified exit IP {}",
                                acc.getClientId(), curIp, exitIp);
                    }
                }
            }
        }

        // 3. Migrate existing broker accounts off fake IPs:
        //    - ProfitMart -> 62.93.164.201:8082
        //    - AngelOne / Motilal / others -> 200.97.177.140:8082
        List<PyBrokerAccountEntity> accounts = brokerAccountRepository.findAll();
        for (PyBrokerAccountEntity acc : accounts) {
            String cidUpper = acc.getClientId() != null ? acc.getClientId().trim().toUpperCase() : "";
            if (cidUpper.matches("^PY-\\d+$") || "NONE".equals(cidUpper)) {
                brokerAccountRepository.delete(acc);
                log.info("[ACCOUNT-CLEANUP] Removed placeholder Demat row with invalid clientId={}", acc.getClientId());
                continue;
            }
            String currentIp = acc.getBrokerRegisteredIp() != null
                    ? acc.getBrokerRegisteredIp().split(":")[0].trim()
                    : "";
            if (isFakeOrLoopback(currentIp)) {
                String targetIp = acc.getBrokerType() == BrokerType.PROFITMART
                        ? PROFITMART_STATIC_IP
                        : PRIMARY_MULTI_BROKER_IP;
                acc.setBrokerRegisteredIp(targetIp + ":8082");
                brokerAccountRepository.save(acc);
                log.info("[IP-POOL] Migrated {} ({}) Static IP: {} -> {}",
                        acc.getClientId(), acc.getBrokerType(), currentIp.isEmpty() ? "<blank>" : currentIp, targetIp);
            }
            if (acc.getBrokerType() == BrokerType.PROFITMART) {
                boolean changed = false;
                if (acc.getSecret() != null) {
                    String k = acc.getSecret().getApiKey();
                    String s = acc.getSecret().getApiSecret();
                    boolean keyPlaceholder = (k == null || k.isBlank()
                            || k.equalsIgnoreCase(acc.getClientId())
                            || k.equalsIgnoreCase(acc.getClientId() + "_U"));
                    if (keyPlaceholder && s != null && !s.isBlank()) {
                        acc.getSecret().setApiKey(s.trim());
                        changed = true;
                    } else if ((s == null || s.isBlank()) && k != null && !k.isBlank()
                            && !k.equalsIgnoreCase(acc.getClientId()) && !k.equalsIgnoreCase(acc.getClientId() + "_U")) {
                        acc.getSecret().setApiSecret(k.trim());
                        changed = true;
                    }
                }
                boolean hasStoredToken = acc.getToken() != null
                        && acc.getToken().getAccessToken() != null
                        && !acc.getToken().getAccessToken().isBlank();
                if ("FAILED".equalsIgnoreCase(acc.getLastLoginStatus())
                        && acc.getLastLoginError() != null
                        && (acc.getLastLoginError().toLowerCase().contains("vendor code")
                            || (!hasStoredToken && acc.getLastLoginError().toLowerCase().contains("token refresh failed")))) {
                    acc.setLastLoginStatus("DISCONNECTED");
                    acc.setLastLoginError("Click Link / OAuth Connect to sign in with ProfitMax");
                    changed = true;
                }
                if (changed) {
                    brokerAccountRepository.save(acc);
                    log.info("[PROFITMART-SYNC] Synced OAuth credentials/status for {}", acc.getClientId());
                }
            }
        }

        // 4. Keep copy-trading child table Static IPs consistent too & purge placeholder PY-* rows
        if (childAccountRepository != null) {
            List<PyCopyTradingChildAccountEntity> children = childAccountRepository.findAll();
            for (PyCopyTradingChildAccountEntity child : children) {
                String cUpper = child.getClientId() != null ? child.getClientId().trim().toUpperCase() : "";
                if (cUpper.matches("^PY-\\d+$") || "NONE".equals(cUpper)) {
                    childAccountRepository.delete(child);
                    continue;
                }
                String current = child.getStaticIp() != null ? child.getStaticIp().split(":")[0].trim() : "";
                boolean isProfitMart = child.getBroker() != null && child.getBroker().toUpperCase().contains("PROFIT");
                if (isFakeOrLoopback(current)) {
                    String targetIp = isProfitMart ? PROFITMART_STATIC_IP : PRIMARY_MULTI_BROKER_IP;
                    if (ipConfigService != null) {
                        String displayExit = ipConfigService.resolveWhitelistIpForDisplay(targetIp);
                        if (!displayExit.isBlank()) targetIp = displayExit;
                    }
                    child.setStaticIp(targetIp);
                    childAccountRepository.save(child);
                } else if (!current.isBlank() && ipConfigService != null) {
                    String resolvedExit = ipConfigService.resolveWhitelistIpForDisplay(current);
                    if (!resolvedExit.isBlank() && !resolvedExit.equals(current)) {
                        child.setStaticIp(resolvedExit);
                        childAccountRepository.save(child);
                        log.info("[IP-POOL] Updated child {} static_ip in DB from {} to exit IP {}",
                                child.getClientId(), current, resolvedExit);
                    }
                }
            }
        }

        // 5. Backfill existing accounts with assigned IPs into py_broker_ip_counter and py_broker_ip_allocation
        if (ipConfigService != null) {
            for (PyBrokerAccountEntity acc : brokerAccountRepository.findAll()) {
                if (Boolean.TRUE.equals(acc.getActive())
                        && acc.getBrokerRegisteredIp() != null
                        && !acc.getBrokerRegisteredIp().isBlank()
                        && !isFakeOrLoopback(acc.getBrokerRegisteredIp())) {
                    ipConfigService.recordReconnectUsage(acc, false);
                }
            }
        }
    }

    private void dropLegacyUniqueIpConstraint() {
        if (jdbcTemplate == null || jdbcTemplate.getDataSource() == null) {
            return;
        }
        String dbProduct = "";
        try (java.sql.Connection conn = jdbcTemplate.getDataSource().getConnection()) {
            dbProduct = conn.getMetaData().getDatabaseProductName();
        } catch (Exception e) {
            log.warn("[IP-POOL] Could not inspect database product metadata: {}", e.getMessage());
            return;
        }
        String lower = dbProduct != null ? dbProduct.toLowerCase() : "";
        if (lower.contains("postgres")) {
            try {
                List<String> pgConstraints = jdbcTemplate.queryForList(
                        "SELECT c.conname FROM pg_constraint c "
                        + "JOIN pg_class t ON c.conrelid = t.oid "
                        + "JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(c.conkey) "
                        + "WHERE t.relname = 'py_broker_ip_config' AND c.contype = 'u' AND a.attname = 'ip_address'",
                        String.class);
                for (String con : pgConstraints) {
                    jdbcTemplate.execute("ALTER TABLE py_broker_ip_config DROP CONSTRAINT IF EXISTS \"" + con + "\"");
                    log.info("[IP-POOL] Dropped legacy Postgres unique constraint {} on py_broker_ip_config.ip_address", con);
                }
                List<String> pgIndexes = jdbcTemplate.queryForList(
                        "SELECT idx.relname FROM pg_index ix "
                        + "JOIN pg_class tbl ON tbl.oid = ix.indrelid "
                        + "JOIN pg_class idx ON idx.oid = ix.indexrelid "
                        + "JOIN pg_attribute a ON a.attrelid = tbl.oid AND a.attnum = ANY(ix.indkey) "
                        + "WHERE tbl.relname = 'py_broker_ip_config' AND ix.indisunique = true AND ix.indisprimary = false AND a.attname = 'ip_address'",
                        String.class);
                for (String idx : pgIndexes) {
                    jdbcTemplate.execute("DROP INDEX IF EXISTS \"" + idx + "\"");
                    log.info("[IP-POOL] Dropped legacy Postgres unique index {} on py_broker_ip_config.ip_address", idx);
                }
            } catch (Exception e) {
                log.warn("[IP-POOL] Non-fatal Postgres unique index cleanup notice: {}", e.getMessage());
            }
        } else if (lower.contains("mysql") || lower.contains("mariadb")) {
            try {
                List<Map<String, Object>> idxs = jdbcTemplate.queryForList(
                        "SHOW INDEX FROM py_broker_ip_config WHERE Column_name = 'ip_address' AND Non_unique = 0");
                for (Map<String, Object> idx : idxs) {
                    Object keyName = idx.get("Key_name");
                    if (keyName != null && !"PRIMARY".equalsIgnoreCase(keyName.toString())) {
                        jdbcTemplate.execute("ALTER TABLE py_broker_ip_config DROP INDEX `" + keyName + "`");
                        log.info("[IP-POOL] Dropped legacy MySQL unique index {} on py_broker_ip_config.ip_address", keyName);
                    }
                }
            } catch (Exception e) {
                log.warn("[IP-POOL] Non-fatal MySQL unique index cleanup notice: {}", e.getMessage());
            }
        }
    }

    private void ensurePoolIp(String ip) {
        if (ipConfigRepository.findByIpAddress(ip).isEmpty()) {
            PyBrokerIpConfigEntity entity = new PyBrokerIpConfigEntity();
            entity.setIpAddress(ip);
            entity.setPortNo(8082);
            if (PRIMARY_MULTI_BROKER_IP.equals(ip)) {
                entity.setExclusiveIp(Boolean.FALSE);
            }
            ipConfigRepository.save(entity);
            log.info("[IP-POOL] Added real multi-broker Static IP to pool: {}", ip);
        }
    }

    public static boolean isFakeOrLoopback(String ip) {
        if (ip == null || ip.isBlank()) return false;
        String clean = ip.split(":")[0].trim();
        return FAKE_POOL_IPS.contains(clean)
                || "127.0.0.1".equals(clean)
                || clean.startsWith("103.159.")
                || clean.startsWith("178.214.")
                || clean.startsWith("74.220.");
    }
}
