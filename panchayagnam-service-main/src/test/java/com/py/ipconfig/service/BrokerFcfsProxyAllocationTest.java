package com.py.ipconfig.service;

import com.py.common.dto.ApiResponse;
import com.py.common.enums.BrokerType;
import com.py.crypto.CryptoService;
import com.py.crypto.EncryptedStringConverter;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.ipconfig.entity.PyBrokerIpAllocationEntity;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.entity.PyBrokerIpCounterEntity;
import com.py.ipconfig.repository.PyBrokerIpAllocationRepository;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.ipconfig.repository.PyBrokerIpCounterRepository;
import com.py.trading.service.PaperTradingService;
import okhttp3.OkHttpClient;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.domain.EntityScan;
import org.springframework.boot.test.autoconfigure.jdbc.AutoConfigureTestDatabase;
import org.springframework.boot.test.autoconfigure.orm.jpa.DataJpaTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.data.jpa.repository.config.EnableJpaRepositories;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.web.client.RestTemplate;

import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

@DataJpaTest
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE)
@ActiveProfiles("h2")
@Import({
        PyBrokerIpConfigService.class,
        BrokerProxyHttpService.class,
        PaperTradingService.class,
        CryptoService.class,
        EncryptedStringConverter.class,
        BrokerFcfsProxyAllocationTest.TestBeans.class
})
@EntityScan(basePackages = {
        "com.py.ipconfig.entity",
        "com.py.demataccount.entity",
        "com.py.entity",
        "com.py.trading.entity"
})
@EnableJpaRepositories(basePackages = {
        "com.py.ipconfig.repository",
        "com.py.demataccount.repository",
        "com.py.repo"
})
@TestPropertySource(properties = {
        "trading.paper-trading.enabled=false",
        "trading.live-trading.enabled=false",
        "app.crypto.broker-encryption-key=MDEyMzQ1Njc4OTAxMjM0NTY3ODkwMTIzNDU2Nzg5MDE=",
        "app.crypto.allow-legacy-plaintext=true"
})
public class BrokerFcfsProxyAllocationTest {

    @TestConfiguration
    static class TestBeans {
        @Bean
        RestTemplate restTemplate() {
            return new RestTemplate();
        }
    }

    @Autowired
    private PyBrokerIpConfigService ipConfigService;

    @Autowired
    private PyBrokerIpConfigRepository ipConfigRepository;

    @Autowired
    private PyBrokerIpCounterRepository counterRepository;

    @Autowired
    private PyBrokerIpAllocationRepository allocationRepository;

    @Autowired
    private PyBrokerAccountRepository accountRepository;

    @Autowired
    private PyUserRepository pyUserRepository;

    @Autowired
    private BrokerProxyHttpService brokerProxyHttpService;

    @Autowired
    private PaperTradingService paperTradingService;

    @BeforeEach
    void setUp() {
        allocationRepository.deleteAll();
        counterRepository.deleteAll();
        accountRepository.deleteAll();
        ipConfigRepository.deleteAll();
    }

    private PyBrokerIpConfigEntity saveProxy(String ip, int proxyPort, String exitIp, boolean exclusive) {
        PyBrokerIpConfigEntity cfg = new PyBrokerIpConfigEntity();
        cfg.setIpAddress(ip);
        cfg.setPortNo(8082);
        cfg.setProxyPort(proxyPort);
        cfg.setProxyType("HTTP");
        cfg.setProxyUsername("u_" + proxyPort);
        cfg.setProxyPassword("p_" + proxyPort);
        cfg.setVerifiedExitIp(exitIp);
        cfg.setExclusiveIp(exclusive);
        cfg.setWhitelistCompatible(true);
        cfg.setEnabled(true);
        return ipConfigRepository.save(cfg);
    }

    @Test
    @DisplayName("1-6 & 8: Independent broker-wise FCFS sequence + DB persistence")
    void testBrokerWiseIndependentFcfsAllocation() {
        // Also seed direct fixed server IP first to verify configured proxies take FCFS priority
        PyBrokerIpConfigEntity serverIp = new PyBrokerIpConfigEntity();
        serverIp.setIpAddress("200.97.177.140");
        serverIp.setPortNo(8082);
        serverIp.setExclusiveIp(false);
        ipConfigRepository.save(serverIp);

        saveProxy("103.10.1.1", 50101, "103.10.1.1", true);
        saveProxy("103.10.1.2", 50102, "103.10.1.2", true);
        saveProxy("103.10.1.3", 50103, "103.10.1.3", true);

        // First Angel One gets 1st available proxy (#1)
        var ang1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG001", null, "AUTO", false);
        assertFalse(ang1.reused());
        assertEquals(1L, ang1.allocation().getSequenceNumber());
        assertEquals("103.10.1.1", ang1.allocation().getProxyIp());
        assertEquals(1L, ang1.brokerCounterValue());

        // Second Angel One gets 2nd available proxy (#2)
        var ang2 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG002", null, "AUTO", false);
        assertFalse(ang2.reused());
        assertEquals(2L, ang2.allocation().getSequenceNumber());
        assertEquals("103.10.1.2", ang2.allocation().getProxyIp());
        assertEquals(2L, ang2.brokerCounterValue());

        // First Motilal gets 1st available proxy (#1 independent counter)
        var mot1 = ipConfigService.allocateOrReuseForConnection(BrokerType.MOTILAL, "MOT001", null, "AUTO", false);
        assertFalse(mot1.reused());
        assertEquals(1L, mot1.allocation().getSequenceNumber());
        assertEquals("103.10.1.1", mot1.allocation().getProxyIp());
        assertEquals(1L, mot1.brokerCounterValue());

        // First Profitmart gets 1st available proxy (#1 independent counter)
        var pm1 = ipConfigService.allocateOrReuseForConnection(BrokerType.PROFITMART, "U8610001", null, "AUTO", false);
        assertFalse(pm1.reused());
        assertEquals(1L, pm1.allocation().getSequenceNumber());
        assertEquals("103.10.1.1", pm1.allocation().getProxyIp());
        assertEquals(1L, pm1.brokerCounterValue());

        // Verify persisted counters in DB
        PyBrokerIpCounterEntity angCounter = counterRepository.findByBrokerType(BrokerType.ANGELONE).orElseThrow();
        PyBrokerIpCounterEntity motCounter = counterRepository.findByBrokerType(BrokerType.MOTILAL).orElseThrow();
        PyBrokerIpCounterEntity pmCounter = counterRepository.findByBrokerType(BrokerType.PROFITMART).orElseThrow();
        assertEquals(2L, angCounter.getLastSequence());
        assertEquals(1L, motCounter.getLastSequence());
        assertEquals(1L, pmCounter.getLastSequence());

        // Verify persisted allocation rows in DB
        assertEquals(4, allocationRepository.findAll().size());
    }

    @Test
    @DisplayName("7: Never allocate the same proxy exit IP twice where exclusive allocation is required")
    void testNeverAllocateSameExitIpTwiceForExclusiveBroker() {
        // Two different proxy endpoints sharing the SAME external NAT exit IP (151.247.89.232)
        saveProxy("62.93.164.201", 50101, "151.247.89.232", true);
        saveProxy("62.93.164.202", 50102, "151.247.89.232", true);
        saveProxy("103.20.20.20", 50103, "103.20.20.20", true);

        var first = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG_A", null, "AUTO", false);
        assertEquals("62.93.164.201", first.allocation().getProxyIp());
        assertEquals("151.247.89.232", first.allocation().getVerifiedExitIp());

        // 2nd allocation MUST skip 62.93.164.202 (same exit IP 151.247.89.232) and pick 103.20.20.20
        var second = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG_B", null, "AUTO", false);
        assertEquals("103.20.20.20", second.allocation().getProxyIp());
        assertEquals("103.20.20.20", second.allocation().getVerifiedExitIp());

        // 3rd allocation must fail cleanly rather than reusing an already-allocated exit IP
        assertThrows(IllegalStateException.class, () ->
                ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG_C", null, "AUTO", false));

        // Explicit manual selection of 62.93.164.202 (colliding exit IP) is also rejected with 409
        ApiResponse<PyBrokerIpConfigEntity> manual = ipConfigService.validateIpForAccount(
                "62.93.164.202", BrokerType.ANGELONE, "ANG_C");
        assertEquals(409, manual.getStatusCode());
    }

    @Test
    @DisplayName("9-10: Reconnect reuses existing assignment without incrementing counter; new connection increments")
    void testReconnectReusesWithoutIncrementingCounter() {
        saveProxy("103.10.1.1", 50101, "103.10.1.1", true);
        saveProxy("103.10.1.2", 50102, "103.10.1.2", true);

        var ang1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ang001", null, "AUTO", false);
        assertEquals(1L, ang1.allocation().getSequenceNumber());
        assertEquals("103.10.1.1", ang1.allocation().getProxyIp());

        var ang2 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG002", null, "AUTO", false);
        assertEquals(2L, ang2.allocation().getSequenceNumber());
        assertEquals("103.10.1.2", ang2.allocation().getProxyIp());

        // Read-only preview for existing ANG001 returns existing reused assignment without touching counter
        Map<String, Object> previewExisting = ipConfigService.previewNextIpForBroker(BrokerType.ANGELONE, "ANG001");
        assertEquals(Boolean.TRUE, previewExisting.get("reused"));
        assertEquals("103.10.1.1", previewExisting.get("ipAddress"));
        assertEquals(2L, counterRepository.findByBrokerType(BrokerType.ANGELONE).orElseThrow().getLastSequence());

        // Simulate disconnect + reconnect of same ANG001 connection
        ipConfigService.deactivateAllocationForConnection(BrokerType.ANGELONE, "ANG001");
        var reconnect = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG001", 99L, "AUTO", false);
        assertTrue(reconnect.reused());
        assertEquals(1L, reconnect.allocation().getSequenceNumber());
        assertEquals("103.10.1.1", reconnect.allocation().getProxyIp());
        assertEquals(99L, reconnect.allocation().getBrokerAccountId());
        // Counter remains 2 (did not increment to 3!)
        assertEquals(2L, counterRepository.findByBrokerType(BrokerType.ANGELONE).orElseThrow().getLastSequence());
    }

    @Test
    @DisplayName("11: Verify actual outgoing IP and broker whitelist compatibility")
    void testVerifyActualOutgoingIpAndWhitelistCompatibility() {
        PyBrokerIpConfigEntity natProxy = saveProxy("62.93.164.201", 50101, null, true);

        BrokerProxyHttpService stubProbeService = new BrokerProxyHttpService() {
            @Override
            protected String executeIpProbe(OkHttpClient client, String url) {
                return "151.247.89.232";
            }
        };

        var result = stubProbeService.verifyProxyAndCompatibility(natProxy, BrokerType.PROFITMART, false);
        assertTrue(result.reachable());
        assertTrue(result.publicIpv4());
        assertFalse(result.symmetric());
        assertTrue(result.whitelistCompatible());
        assertEquals("151.247.89.232", result.verifiedExitIp());

        // Test private IPv4 rejection
        PyBrokerIpConfigEntity privateProxy = saveProxy("10.0.0.5", 50109, null, true);
        BrokerProxyHttpService privateProbeService = new BrokerProxyHttpService() {
            @Override
            protected String executeIpProbe(OkHttpClient client, String url) {
                return "192.168.1.50";
            }
        };
        var privateResult = privateProbeService.verifyProxyAndCompatibility(privateProxy, BrokerType.ANGELONE, false);
        assertTrue(privateResult.reachable());
        assertFalse(privateResult.publicIpv4());
        assertFalse(privateResult.whitelistCompatible());

        // Verify IP whitelist mismatch check through controller/service API
        natProxy.setVerifiedExitIp("151.247.89.232");
        ipConfigRepository.save(natProxy);
        var mismatch = ipConfigService.verifyProxyAndWhitelist("62.93.164.201", BrokerType.PROFITMART, "62.93.164.201", false);
        // Live probe uses real service which won't reach proxy in offline test; validate verifyProxyAndCompatibility behavior:
        assertNotNull(mismatch);
        assertFalse(BrokerProxyHttpService.isPublicStaticIpv4("127.0.0.1"));
        assertFalse(BrokerProxyHttpService.isPublicStaticIpv4("192.168.1.1"));
        assertTrue(BrokerProxyHttpService.isPublicStaticIpv4("103.10.1.1"));
    }

    @Test
    @DisplayName("Per-connection proxy isolation routes AngelOne #1/#2 & Motilal #1 independently and keeps 200.97.177.140 direct")
    void testPerClientProxyRoutingAndFixedServerDirect() {
        saveProxy("103.10.1.1", 50101, "103.10.1.1", true);
        saveProxy("103.10.1.2", 50102, "103.10.1.2", true);
        PyBrokerIpConfigEntity fixed = new PyBrokerIpConfigEntity();
        fixed.setIpAddress("200.97.177.140");
        fixed.setPortNo(8082);
        fixed.setExclusiveIp(false);
        ipConfigRepository.save(fixed);

        var ang1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG1", null, "AUTO", false);
        var ang2 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG2", null, "AUTO", false);
        var mot1 = ipConfigService.allocateOrReuseForConnection(BrokerType.MOTILAL, "MOT1", null, "AUTO", false);

        var ctxA1 = brokerProxyHttpService.resolveContext("http://" + ang1.allocation().getProxyIp() + ":8082", "ANG1");
        var ctxA2 = brokerProxyHttpService.resolveContext("http://" + ang2.allocation().getProxyIp() + ":8082", "ANG2");
        var ctxM1 = brokerProxyHttpService.resolveContext("http://" + mot1.allocation().getProxyIp() + ":8082", "MOT1");
        var ctxFixed = brokerProxyHttpService.resolveContext("http://200.97.177.140:8082", null);

        assertNotNull(ctxA1);
        assertNotNull(ctxA2);
        assertNotNull(ctxM1);
        assertNull(ctxFixed, "Fixed server IP 200.97.177.140 must always remain direct");

        assertEquals("103.10.1.1", ctxA1.exitIp());
        assertEquals("103.10.1.2", ctxA2.exitIp());
        assertEquals("103.10.1.1", ctxM1.exitIp());
        assertNotSame(ctxA1.client(), ctxA2.client());

        // Scoped ThreadLocal context propagates inside runWithProxyContext and clears afterward
        assertNull(BrokerProxyHttpService.currentScopedClient());
        String observedInside = brokerProxyHttpService.runWithProxyContext(
                "http://103.10.1.2:8082", "ANG2", BrokerProxyHttpService::currentScopedExitIp);
        assertEquals("103.10.1.2", observedInside);
        assertNull(BrokerProxyHttpService.currentScopedClient());
    }

    @Test
    @DisplayName("ProxySeller NAT IP (62.93.164.201 -> 151.247.89.232) resolves by both IPs, prevents phantom row, and blocks Hostinger fallback")
    void testNatExitIpResolutionShadowPreventionAndStrictGuard() {
        PyBrokerIpConfigEntity hostinger = new PyBrokerIpConfigEntity();
        hostinger.setIpAddress("200.97.177.140");
        hostinger.setPortNo(8082);
        hostinger.setExclusiveIp(false);
        ipConfigRepository.save(hostinger);

        saveProxy("62.93.164.201", 50101, "151.247.89.232", true);

        // 1. Preview exposes proxyIp=62.93.164.201 and whitelistIp=151.247.89.232
        Map<String, Object> preview = ipConfigService.previewNextIpForBroker(BrokerType.PROFITMART, null);
        assertEquals("62.93.164.201", preview.get("proxyIp"));
        assertEquals("151.247.89.232", preview.get("verifiedExitIp"));
        assertEquals("151.247.89.232", preview.get("whitelistIp"));

        // 2. Resolving either 62.93.164.201 OR 151.247.89.232 uses the 62.93.164.201:50101 proxy client
        var byIngress = brokerProxyHttpService.resolveContext("http://62.93.164.201:8082", null);
        var byExit = brokerProxyHttpService.resolveContext("http://151.247.89.232:8082", null);
        assertNotNull(byIngress);
        assertNotNull(byExit);
        assertSame(byIngress.client(), byExit.client());
        assertEquals("62.93.164.201", byExit.proxyIp());
        assertEquals("151.247.89.232", byExit.exitIp());
        assertTrue(byExit.strictProxyRequired());

        // 3. Passing 151.247.89.232 to validateIpForAccount resolves to 62.93.164.201 without creating a shadow row
        ApiResponse<PyBrokerIpConfigEntity> validated = ipConfigService.validateIpForAccount(
                "151.247.89.232", BrokerType.PROFITMART, "U8610001");
        assertEquals(200, validated.getStatusCode());
        assertEquals("62.93.164.201", validated.getData().getIpAddress());
        assertTrue(ipConfigRepository.findByIpAddress("151.247.89.232").isEmpty());

        // 4. Allocate and verify strict anti-Hostinger-fallback guard when proxy port is disabled
        var alloc = ipConfigService.allocateOrReuseForConnection(
                BrokerType.PROFITMART, "U8610001", null, "151.247.89.232", false);
        assertEquals("62.93.164.201", alloc.allocation().getProxyIp());
        assertEquals("151.247.89.232", alloc.allocation().getWhitelistIp());
        assertEquals("151.247.89.232", ipConfigService.resolveWhitelistIpForDisplay("62.93.164.201:8082"));

        var reconnectWithExitIp = ipConfigService.allocateOrReuseForConnection(
                BrokerType.PROFITMART, "U8610001", null, "151.247.89.232", false);
        assertTrue(reconnectWithExitIp.reused());
        assertEquals(1L, reconnectWithExitIp.brokerCounterValue());

        PyBrokerIpConfigEntity brokenCfg = ipConfigRepository.findByIpAddress("62.93.164.201").orElseThrow();
        brokenCfg.setProxyPort(null);
        ipConfigRepository.save(brokenCfg);
        brokerProxyHttpService.evictAll();

        assertThrows(IllegalStateException.class, () ->
                brokerProxyHttpService.resolveContext("http://62.93.164.201:8082", "U8610001"));
    }

    @Test
    @DisplayName("saveIpAddresses handles plain IPs, ip:port, and ip:port:user:pass cleanly without proxy UI card")
    void testSaveIpAddressesSupportsPlainAndProxyFormats() {
        var resp = ipConfigService.saveIpAddresses(java.util.List.of(
                "200.97.177.140",
                "127.0.0.1:59999:testuser:testpass",
                "http://u2:p2@127.0.0.2:59998"));
        assertEquals(200, resp.getStatusCode());
        assertEquals(3, resp.getData().size());

        var plain = ipConfigRepository.findByIpAddress("200.97.177.140").orElseThrow();
        assertEquals(8082, plain.getPortNo());
        assertNull(plain.getProxyPort());

        var proxyLine = ipConfigRepository.findByIpAddress("127.0.0.1").orElseThrow();
        assertEquals(8082, proxyLine.getPortNo());
        assertEquals(59999, proxyLine.getProxyPort());
        assertEquals("testuser", proxyLine.getProxyUsername());
        assertEquals("testpass", proxyLine.getProxyPassword());
        assertEquals("HTTP", proxyLine.getProxyType());

        var uriLine = ipConfigRepository.findByIpAddress("127.0.0.2").orElseThrow();
        assertEquals(59998, uriLine.getProxyPort());
        assertEquals("u2", uriLine.getProxyUsername());
        assertEquals("p2", uriLine.getProxyPassword());
    }

    @Test
    @DisplayName("Interleaved multi-broker selection assigns Angel->ip1, Motilal->ip1, Upstox->ip1, Angel->ip2, Zerodha->ip1, Angel->ip3, Motilal->ip2")
    void testInterleavedMultiBrokerNonRepeatedSequence() {
        saveProxy("62.93.164.201", 50101, "151.247.89.201", true);
        saveProxy("62.93.164.202", 50101, "151.247.89.202", true);
        saveProxy("62.93.164.203", 50101, "151.247.89.203", true);

        assertEquals("151.247.89.201", ipConfigService.previewNextIpForBroker(BrokerType.ANGELONE, null).get("whitelistIp"));
        var ang1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG1", null, "AUTO", false);
        assertEquals("151.247.89.201", ang1.allocation().getWhitelistIp());

        assertEquals("151.247.89.201", ipConfigService.previewNextIpForBroker(BrokerType.MOTILAL, null).get("whitelistIp"));
        var mot1 = ipConfigService.allocateOrReuseForConnection(BrokerType.MOTILAL, "MOT1", null, "AUTO", false);
        assertEquals("151.247.89.201", mot1.allocation().getWhitelistIp());

        assertEquals("151.247.89.201", ipConfigService.previewNextIpForBroker(BrokerType.UPSTOX, null).get("whitelistIp"));
        var ups1 = ipConfigService.allocateOrReuseForConnection(BrokerType.UPSTOX, "UPS1", null, "AUTO", false);
        assertEquals("151.247.89.201", ups1.allocation().getWhitelistIp());

        assertEquals("151.247.89.202", ipConfigService.previewNextIpForBroker(BrokerType.ANGELONE, null).get("whitelistIp"));
        var ang2 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG2", null, "AUTO", false);
        assertEquals("151.247.89.202", ang2.allocation().getWhitelistIp());

        assertEquals("151.247.89.201", ipConfigService.previewNextIpForBroker(BrokerType.ZERODHA, null).get("whitelistIp"));
        var zer1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ZERODHA, "ZER1", null, "AUTO", false);
        assertEquals("151.247.89.201", zer1.allocation().getWhitelistIp());

        assertEquals("151.247.89.203", ipConfigService.previewNextIpForBroker(BrokerType.ANGELONE, null).get("whitelistIp"));
        var ang3 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG3", null, "AUTO", false);
        assertEquals("151.247.89.203", ang3.allocation().getWhitelistIp());

        assertEquals("151.247.89.202", ipConfigService.previewNextIpForBroker(BrokerType.MOTILAL, null).get("whitelistIp"));
        var mot2 = ipConfigService.allocateOrReuseForConnection(BrokerType.MOTILAL, "MOT2", null, "AUTO", false);
        assertEquals("151.247.89.202", mot2.allocation().getWhitelistIp());

        // Pool exhausted for ANGELONE (3/3 used): preview flags exhausted instead of repeating ip1
        var ang4Preview = ipConfigService.previewNextIpForBroker(BrokerType.ANGELONE, null);
        assertEquals(true, ang4Preview.get("exhausted"));
        assertEquals("", ang4Preview.get("whitelistIp"));
    }

    @Test
    @DisplayName("Shared Proxy-Seller gateway IP (62.93.164.201) with 5 distinct proxy usernames creates 5 pool/report entries & allocates non-repeated Exit IPs")
    void testSharedGatewayMultiAuthProxiesAllocateAndReportDistinctly() {
        var saveResp = ipConfigService.saveIpAddresses(java.util.List.of(
                "62.93.164.201:50101:5lecQTwZ_1:pass1",
                "62.93.164.201:50101:5lecQTwZ_2:pass2",
                "62.93.164.201:50101:5lecQTwZ_3:pass3",
                "62.93.164.201:50101:5lecQTwZ_4:pass4",
                "62.93.164.201:50101:5lecQTwZ_5:pass5"
        ));
        assertEquals(200, saveResp.getStatusCode());
        assertEquals(5, saveResp.getData().size());

        java.util.List<PyBrokerIpConfigEntity> all = ipConfigRepository.findAllByIpAddressOrderByIdAsc("62.93.164.201");
        assertEquals(5, all.size());
        for (int i = 0; i < all.size(); i++) {
            all.get(i).setVerifiedExitIp("151.247.89." + (101 + i));
        }
        ipConfigRepository.saveAll(all);

        assertEquals(5, ipConfigService.getAllIpAddresses().size());
        assertEquals(5, ipConfigService.getConsolidatedIpReport().getTotalIpCount());

        var a1 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG101", null, "AUTO", false);
        var a2 = ipConfigService.allocateOrReuseForConnection(BrokerType.ANGELONE, "ANG102", null, "AUTO", false);
        assertEquals("151.247.89.101", a1.allocation().getWhitelistIp());
        assertEquals("151.247.89.102", a2.allocation().getWhitelistIp());

        var ctx1 = brokerProxyHttpService.resolveContext(null, "ANG101");
        var ctx2 = brokerProxyHttpService.resolveContext(null, "ANG102");
        assertNotNull(ctx1);
        assertNotNull(ctx2);
        assertEquals("151.247.89.101", ctx1.exitIp());
        assertEquals("151.247.89.102", ctx2.exitIp());
        assertNotSame(ctx1.client(), ctx2.client());
    }

    @Test
    @DisplayName("reconcileExclusiveBrokerAllocations restores distinct non-colliding exit IPs per broker & preserves SUCCESS accounts")
    void testReconcileRestoresDistinctExclusiveIpsWhenCollapsed() {
        PyBrokerIpConfigEntity p1 = saveProxy("62.93.164.201", 50101, "151.243.146.142", true);
        PyBrokerIpConfigEntity p2 = saveProxy("62.93.164.201", 50101, "151.247.89.32", true);
        p2.setProxyUsername("u_50102");
        ipConfigRepository.save(p2);
        PyBrokerIpConfigEntity p3 = saveProxy("62.93.164.201", 50101, "178.94.182.1", true);
        p3.setProxyUsername("u_50103");
        ipConfigRepository.save(p3);
        PyBrokerIpConfigEntity p4 = saveProxy("62.93.164.201", 50101, "82.38.232.36", true);
        p4.setProxyUsername("u_50104");
        ipConfigRepository.save(p4);

        PyUser owner = new PyUser();
        owner.setFullName("Test Client");
        owner.setEmail("reconcile@test.com");
        owner.setPhoneNumber("9998887776");
        owner.setMpin("1234");
        owner.setRole(PyUser.Role.USER);
        owner = pyUserRepository.save(owner);

        // Simulate all 4 AngelOne + 4 ProfitMart collapsed onto the same 151.243.146.142 IP
        String[] angIds = {"D60759", "D463572", "AACM939312", "AABW410382"};
        for (int i = 0; i < angIds.length; i++) {
            PyBrokerAccountEntity a = new PyBrokerAccountEntity();
            a.setPyUser(owner);
            a.setUserName("Ang " + i);
            a.setClientId(angIds[i]);
            a.setBrokerType(BrokerType.ANGELONE);
            a.setActive(true);
            a.setLastLoginStatus(i == 0 ? "FAILED" : "SUCCESS");
            a.setBrokerRegisteredIp("151.243.146.142:8082");
            accountRepository.save(a);
        }
        String[] pmIds = {"U8610003", "U8610001", "U8610002", "U0760002"};
        for (int i = 0; i < pmIds.length; i++) {
            PyBrokerAccountEntity p = new PyBrokerAccountEntity();
            p.setPyUser(owner);
            p.setUserName("PM " + i);
            p.setClientId(pmIds[i]);
            p.setBrokerType(BrokerType.PROFITMART);
            p.setActive(true);
            p.setLastLoginStatus(pmIds[i].equals("U0760002") ? "SUCCESS" : "DISCONNECTED");
            p.setBrokerRegisteredIp("151.243.146.142:8082");
            accountRepository.save(p);
        }

        ipConfigService.reconcileExclusiveBrokerAllocations();

        java.util.Set<String> angExits = new java.util.HashSet<>();
        for (String cid : angIds) {
            angExits.add(accountRepository.findByClientIdIgnoreCase(cid).orElseThrow().getBrokerRegisteredIp());
        }
        assertEquals(4, angExits.size(), "All 4 AngelOne accounts must have 4 distinct exclusive exit IPs");

        java.util.Set<String> pmExits = new java.util.HashSet<>();
        for (String cid : pmIds) {
            pmExits.add(accountRepository.findByClientIdIgnoreCase(cid).orElseThrow().getBrokerRegisteredIp());
        }
        assertEquals(4, pmExits.size(), "All 4 ProfitMart accounts must have 4 distinct exclusive exit IPs");
        assertEquals("151.243.146.142:8082",
                accountRepository.findByClientIdIgnoreCase("U0760002").orElseThrow().getBrokerRegisteredIp(),
                "Live SUCCESS account U0760002 must preserve its working IP");
    }

    @Test
    @DisplayName("reconcileExclusiveBrokerAllocations preserves distinct non-colliding registered IPs even when stale allocations differ and leaves other brokers untouched")
    void testReconcilePreservesDistinctRegisteredIpEvenOverStaleAllocation() {
        PyBrokerIpConfigEntity p1 = saveProxy("62.93.164.201", 50101, "151.247.89.232", true);
        PyBrokerIpConfigEntity p2 = saveProxy("62.93.164.201", 50101, "151.247.89.32", true);
        p2.setProxyUsername("u_50102");
        p2 = ipConfigRepository.save(p2);
        PyBrokerIpConfigEntity p3 = saveProxy("62.93.164.201", 50101, "178.94.182.1", true);
        p3.setProxyUsername("u_50103");
        p3 = ipConfigRepository.save(p3);
        PyBrokerIpConfigEntity p4 = saveProxy("62.93.164.201", 50101, "82.38.232.36", true);
        p4.setProxyUsername("u_50104");
        p4 = ipConfigRepository.save(p4);

        PyUser owner = new PyUser();
        owner.setFullName("Test Client");
        owner.setEmail("preserve@test.com");
        owner.setPhoneNumber("9998887775");
        owner.setMpin("1234");
        owner.setRole(PyUser.Role.USER);
        owner = pyUserRepository.save(owner);

        // AngelOne accounts with explicit distinct exit IPs (including FAILED status)
        PyBrokerAccountEntity d60 = new PyBrokerAccountEntity();
        d60.setPyUser(owner);
        d60.setUserName("D60759");
        d60.setClientId("D60759");
        d60.setBrokerType(BrokerType.ANGELONE);
        d60.setActive(true);
        d60.setLastLoginStatus("FAILED");
        d60.setBrokerRegisteredIp("151.247.89.232:8082");
        d60 = accountRepository.save(d60);

        PyBrokerAccountEntity d46 = new PyBrokerAccountEntity();
        d46.setPyUser(owner);
        d46.setUserName("D463572");
        d46.setClientId("D463572");
        d46.setBrokerType(BrokerType.ANGELONE);
        d46.setActive(true);
        d46.setLastLoginStatus("SUCCESS");
        d46.setBrokerRegisteredIp("151.247.89.32:8082");
        d46 = accountRepository.save(d46);

        // Stale allocation pointing D60759 to p4 (82.38.232.36) should NOT overwrite D60759's explicit 151.247.89.232
        PyBrokerIpAllocationEntity stale = new PyBrokerIpAllocationEntity();
        stale.setBrokerType(BrokerType.ANGELONE);
        stale.setConnectionKey("D60759");
        stale.setClientId("D60759");
        stale.setBrokerAccountId(d60.getId());
        stale.setSequenceNumber(1L);
        stale.setProxyConfigId(p4.getId());
        stale.setProxyIp(p4.getIpAddress());
        stale.setProxyPort(p4.getProxyPort());
        stale.setVerifiedExitIp(p4.getVerifiedExitIp());
        stale.setWhitelistIp(p4.getVerifiedExitIp());
        stale.setExclusiveRequired(true);
        stale.setActive(true);
        allocationRepository.save(stale);

        // ProfitMart account on 82.38.232.36 must remain untouched
        PyBrokerAccountEntity pm = new PyBrokerAccountEntity();
        pm.setPyUser(owner);
        pm.setUserName("U8610003");
        pm.setClientId("U8610003");
        pm.setBrokerType(BrokerType.PROFITMART);
        pm.setActive(true);
        pm.setLastLoginStatus("SUCCESS");
        pm.setBrokerRegisteredIp("82.38.232.36:8082");
        accountRepository.save(pm);

        ipConfigService.reconcileExclusiveBrokerAllocations();

        assertEquals("151.247.89.232:8082",
                accountRepository.findByClientIdIgnoreCase("D60759").orElseThrow().getBrokerRegisteredIp());
        assertEquals("151.247.89.32:8082",
                accountRepository.findByClientIdIgnoreCase("D463572").orElseThrow().getBrokerRegisteredIp());
        assertEquals("82.38.232.36:8082",
                accountRepository.findByClientIdIgnoreCase("U8610003").orElseThrow().getBrokerRegisteredIp());
        assertEquals(p1.getId(),
                allocationRepository.findByBrokerTypeAndConnectionKey(BrokerType.ANGELONE, "D60759")
                        .orElseThrow().getProxyConfigId());
    }

    @Test
    @DisplayName("Deduplicate pool collapses 13 repeated rows to exact 7 IPs (200.97.177.140 + 6 proxies) and pins ROJS1201 + S559395")
    void testDeduplicatePoolToSevenUniqueAndPinServerMultiBrokerAccounts() {
        // Seed 1 server IP + 6 proxies + duplicate rows + legacy unproxied 62.93.164.201 = 14 -> collapses to 7!
        PyBrokerIpConfigEntity srv = new PyBrokerIpConfigEntity();
        srv.setIpAddress("200.97.177.140");
        srv.setPortNo(8083);
        srv.setExclusiveIp(false);
        ipConfigRepository.save(srv);

        String[] sixProxies = {
                "151.247.89.232", "151.242.178.134", "151.243.146.142",
                "151.247.89.32", "178.94.182.1", "82.38.232.36"
        };
        for (int i = 0; i < sixProxies.length; i++) {
            // Unproxied duplicate row saved earlier
            PyBrokerIpConfigEntity dupPlain = new PyBrokerIpConfigEntity();
            dupPlain.setIpAddress(sixProxies[i]);
            dupPlain.setPortNo(8082);
            ipConfigRepository.save(dupPlain);
            // Active proxied row
            saveProxy(sixProxies[i], 50101 + i, sixProxies[i], true);
        }
        // Plus unproxied legacy 62.93.164.201 row
        PyBrokerIpConfigEntity legacyGw = new PyBrokerIpConfigEntity();
        legacyGw.setIpAddress("62.93.164.201");
        legacyGw.setPortNo(8082);
        ipConfigRepository.save(legacyGw);

        Map<String, Object> dedup = ipConfigService.deduplicateIpPool();
        assertEquals(7, ((Number) dedup.get("remainingPoolCount")).intValue());
        assertEquals(7, ipConfigService.getAllIpAddresses().size());
        assertEquals(7, ipConfigService.getConsolidatedIpReport().getTotalIpCount());

        PyUser owner = new PyUser();
        owner.setFullName("Owner User");
        owner.setEmail("owner@test.com");
        owner.setPhoneNumber("9888877776");
        owner.setMpin("1234");
        owner.setRole(PyUser.Role.USER);
        owner = pyUserRepository.save(owner);

        PyBrokerAccountEntity s559 = new PyBrokerAccountEntity();
        s559.setPyUser(owner);
        s559.setUserName("S559395");
        s559.setClientId("S559395");
        s559.setBrokerType(BrokerType.ANGELONE);
        s559.setActive(true);
        accountRepository.save(s559);

        PyBrokerAccountEntity rojs = new PyBrokerAccountEntity();
        rojs.setPyUser(owner);
        rojs.setUserName("ROJS1201");
        rojs.setClientId("ROJS1201");
        rojs.setBrokerType(BrokerType.PROFITMART);
        rojs.setActive(true);
        accountRepository.save(rojs);

        ipConfigService.assignIpToAccount(BrokerType.ANGELONE, "S559395", "200.97.177.140", false);
        ipConfigService.assignIpToAccount(BrokerType.PROFITMART, "ROJS1201", "200.97.177.140", false);
        ipConfigService.assignIpToAccount(BrokerType.MOTILAL, "MOT101", "200.97.177.140", false);
        ipConfigService.assignIpToAccount(BrokerType.ZERODHA, "ZER101", "200.97.177.140", false);
        ipConfigService.assignIpToAccount(BrokerType.UPSTOX, "UPS101", "200.97.177.140", false);

        // Same broker (2nd ANGELONE) is rejected from 200.97.177.140 (unless pinned)
        var dupAngel = ipConfigService.validateIpForAccount("200.97.177.140", BrokerType.ANGELONE, "ANG999");
        assertEquals(409, dupAngel.getStatusCode());

        // Report shows exact 7 IPs, with 200.97.177.140 IN USE holding ROJS1201 + S559395 + other brokers
        var report = ipConfigService.getConsolidatedIpReport();
        assertEquals(7, report.getTotalIpCount());
        var serverReport = report.getDetails().stream()
                .filter(d -> "200.97.177.140".equals(d.getIpAddress()))
                .findFirst()
                .orElseThrow();
        assertTrue(serverReport.getAccounts().size() >= 2);
        assertEquals("200.97.177.140:8083", accountRepository.findByClientIdIgnoreCase("S559395").orElseThrow().getBrokerRegisteredIp());
        assertEquals("200.97.177.140:8083", accountRepository.findByClientIdIgnoreCase("ROJS1201").orElseThrow().getBrokerRegisteredIp());
    }

    @Test
    @DisplayName("12: Live trading stays disabled in configuration and PaperTradingService blocks live orders")
    void testLiveTradingRemainsDisabled() {
        assertFalse(paperTradingService.isLiveTradingEnabled(), "Live trading must stay disabled");
        assertThrows(IllegalStateException.class, () -> paperTradingService.validateLiveOrderAllowed());
    }
}
