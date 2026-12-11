package com.py.demataccount;

import com.py.common.enums.BrokerType;
import com.py.common.util.TotpUtil;
import com.py.demataccount.controller.UnifiedOAuthController;
import com.py.demataccount.dto.DematAccountAddRequest;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.service.impl.BrokerLoginService;
import com.py.demataccount.utils.BrokerProfileLoader;
import com.py.demataccount.utils.BrokerTokenSecretManager;
import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import com.py.ipconfig.repository.PyBrokerIpConfigRepository;
import com.py.ipconfig.service.BrokerProxyHttpService;
import com.py.ipconfig.service.PyBrokerIpConfigService;
import com.py.utils.AngelOneMicroserviceClient;
import com.py.utils.DhanMicroserviceClient;
import com.py.utils.GoodwillMicroserviceClient;
import com.py.utils.MotilalMicroserviceClient;
import com.py.utils.ProfitmartMicroserviceClient;
import com.py.utils.UpstoxMicroserviceClient;
import com.py.utils.ZerodhaMicroserviceClient;
import org.json.JSONObject;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
public class MultiBrokerLoginAndOAuthTest {

    @Mock
    private PyBrokerAccountRepository accountRepository;
    @Mock
    private PyBrokerIpConfigRepository ipConfigRepository;
    @Mock
    private BrokerTokenSecretManager tokenSecretManager;
    @Mock
    private ZerodhaMicroserviceClient zerodhaClient;
    @Mock
    private UpstoxMicroserviceClient upstoxClient;
    @Mock
    private GoodwillMicroserviceClient goodwillClient;
    @Mock
    private ProfitmartMicroserviceClient profitmartClient;
    @Mock
    private AngelOneMicroserviceClient angelOneClient;
    @Mock
    private MotilalMicroserviceClient motilalClient;
    @Mock
    private DhanMicroserviceClient dhanClient;
    @Mock
    private BrokerProfileLoader profileLoader;
    @Mock
    private TotpUtil totpUtil;
    @Mock
    private PyBrokerIpConfigService ipConfigService;
    @Mock
    private BrokerProxyHttpService brokerProxyHttpService;

    @InjectMocks
    private UnifiedOAuthController oauthController;

    @Test
    @DisplayName("Zerodha & Upstox direct adapters support in-process token simulation & strict credential errors")
    void testDirectZerodhaUpstoxGoodwillValidation() {
        ZerodhaMicroserviceClient z = new ZerodhaMicroserviceClient();
        JSONObject zSim = z.login("http://200.97.177.140:8082", "ZR1001", "k", "s", "SIM-REQ-123");
        assertTrue(zSim.optBoolean("status"));
        assertTrue(zSim.optString("accessToken").startsWith("PAPER-KITE-ACCESS-"));
        assertThrows(RuntimeException.class, () -> z.login("http://200.97.177.140:8082", "ZR1001", "k", "s", ""));

        UpstoxMicroserviceClient u = new UpstoxMicroserviceClient();
        JSONObject uSim = u.login("http://200.97.177.140:8082", "UP1001", "k", "s", "SIM-CODE-123", "https://api.panchayagnam.com/api/v1/oauth/callback/UPSTOX");
        assertTrue(uSim.optBoolean("status"));
        assertTrue(uSim.optString("accessToken").startsWith("PAPER-UPSTOX-ACCESS-"));
        assertThrows(RuntimeException.class, () -> u.login("http://200.97.177.140:8082", "UP1001", "k", "s", "", ""));

        GoodwillMicroserviceClient g = new GoodwillMicroserviceClient();
        assertThrows(RuntimeException.class, () -> g.login("http://200.97.177.140:8082", "GW1001", "", "", "1234"));
    }

    @Test
    @DisplayName("Direct BrokerProxyHttpService.requireHttpClient blocks direct VPS fallback under strict proxy scope and returns scoped proxy client when present")
    void testRequireHttpClientEnforcesStrictProxy() {
        BrokerProxyHttpService proxyService = new BrokerProxyHttpService();
        okhttp3.OkHttpClient directClient = new okhttp3.OkHttpClient();
        okhttp3.OkHttpClient scopedProxyClient = new okhttp3.OkHttpClient();

        var brokenStrictCtx = new BrokerProxyHttpService.ScopedProxyContext(
                null, "62.93.164.201", "151.247.89.232", "C1", true);
        assertThrows(IllegalStateException.class, () ->
                proxyService.runWithExplicitContext(brokenStrictCtx,
                        () -> BrokerProxyHttpService.requireHttpClient(directClient, "ZERODHA")));

        var validStrictCtx = new BrokerProxyHttpService.ScopedProxyContext(
                scopedProxyClient, "62.93.164.201", "151.247.89.232", "C1", true);
        okhttp3.OkHttpClient resolved = proxyService.runWithExplicitContext(validStrictCtx,
                () -> BrokerProxyHttpService.requireHttpClient(directClient, "ZERODHA"));
        assertSame(scopedProxyClient, resolved);
    }

    @Test
    @DisplayName("OAuth connect validates missing keys safely and escapes JS apostrophes in error HTML")
    void testOAuthMissingKeyAndEscaping() throws Exception {
        ReflectionTestUtils.setField(oauthController, "paperTradingEnabled", false);
        ReflectionTestUtils.setField(oauthController, "publicApiUrl", "https://api.panchayagnam.com");

        MockHttpServletRequest req = new MockHttpServletRequest();
        MockHttpServletResponse res = new MockHttpServletResponse();
        when(accountRepository.findByClientIdIgnoreCase("O'NEIL")).thenReturn(Optional.empty());
        when(accountRepository.findByClientId("O'NEIL")).thenReturn(Optional.empty());

        oauthController.initiateConnect("ZERODHA", "O'NEIL", req, res);
        assertEquals(404, res.getStatus());
        String html = res.getContentAsString();
        assertTrue(html.contains("BROKER_AUTH_FAILED"));
        assertTrue(html.contains("\\'"), "Single quotes in clientId/error must be JS-escaped in postMessage");

        // Now test missing API Key for ZERODHA
        PyBrokerAccountEntity acc = new PyBrokerAccountEntity();
        acc.setClientId("ZR777");
        acc.setBrokerType(BrokerType.ZERODHA);
        acc.setSecret(new PyBrokerSecret());
        when(accountRepository.findByClientIdIgnoreCase("ZR777")).thenReturn(Optional.of(acc));

        MockHttpServletResponse res2 = new MockHttpServletResponse();
        oauthController.initiateConnect("ZERODHA", "ZR777", req, res2);
        assertEquals(400, res2.getStatus());
        assertTrue(res2.getContentAsString().contains("API Key or API Secret is missing"));
    }

    @Test
    @DisplayName("AngelOne OAuth connect authenticates in-place directly instead of dead portal redirect")
    void testDirectAngelOneConnect() throws Exception {
        ReflectionTestUtils.setField(oauthController, "paperTradingEnabled", false);
        ReflectionTestUtils.setField(oauthController, "publicApiUrl", "https://api.panchayagnam.com");
        ReflectionTestUtils.setField(oauthController, "publicUiUrl", "https://www.panchayagnam.com");

        PyBrokerAccountEntity acc = new PyBrokerAccountEntity();
        acc.setClientId("S559395");
        acc.setBrokerType(BrokerType.ANGELONE);
        acc.setBrokerRegisteredIp("200.97.177.140:8082");
        PyBrokerSecret sec = new PyBrokerSecret();
        sec.setApiKey("angkey");
        sec.setPassword("1234");
        sec.setTotpSecret("JBSWY3DPEHPK3PXP");
        acc.setSecret(sec);
        acc.setToken(new PyBrokerToken());

        when(accountRepository.findByClientIdIgnoreCase("S559395")).thenReturn(Optional.of(acc));
        when(totpUtil.generate("JBSWY3DPEHPK3PXP")).thenReturn("654321");
        when(angelOneClient.login("http://200.97.177.140:8082", "S559395", "1234", "654321", "angkey"))
                .thenReturn(new JSONObject().put("status", true).put("jwtToken", "JWT-LIVE-OK"));

        MockHttpServletRequest req = new MockHttpServletRequest();
        MockHttpServletResponse res = new MockHttpServletResponse();
        oauthController.initiateConnect("ANGELONE", "S559395", req, res);

        assertEquals(200, res.getStatus());
        assertTrue(res.getContentAsString().contains("BROKER_CONNECTED"));
        assertEquals("SUCCESS", acc.getLastLoginStatus());
        verify(tokenSecretManager).updateToken(any(PyBrokerToken.class), any(JSONObject.class), eq(BrokerType.ANGELONE));
    }

    @Test
    @DisplayName("ProfitMart OAuth callback resolves _U uid suffix cleanly to base clientId")
    void testProfitMartCallbackStripsUnderscoreU() {
        ReflectionTestUtils.setField(oauthController, "paperTradingEnabled", false);
        ReflectionTestUtils.setField(oauthController, "publicUiUrl", "https://www.panchayagnam.com");

        PyBrokerAccountEntity acc = new PyBrokerAccountEntity();
        acc.setClientId("U8610001");
        acc.setBrokerType(BrokerType.PROFITMART);
        acc.setBrokerRegisteredIp("62.93.164.201:8082");
        PyBrokerSecret sec = new PyBrokerSecret();
        sec.setApiKey("U8610001_U");
        sec.setApiSecret("MYSECRET64CHAR");
        acc.setSecret(sec);
        acc.setToken(new PyBrokerToken());

        when(accountRepository.findByClientIdIgnoreCase("U8610001_U")).thenReturn(Optional.empty());
        when(accountRepository.findByClientId("U8610001_U")).thenReturn(Optional.empty());
        when(accountRepository.findByClientIdIgnoreCase("U8610001")).thenReturn(Optional.of(acc));
        when(profitmartClient.login(eq(BrokerType.PROFITMART), eq("U8610001"), eq("auth123"), anyString()))
                .thenReturn(new JSONObject().put("stat", "Ok").put("susertoken", "PM-TOKEN-OK"));

        MockHttpServletRequest req = new MockHttpServletRequest();
        ResponseEntity<String> resp = oauthController.handleCallback(
                "PROFITMART", null, "auth123", null, null, null, null, null, null, "U8610001_U", null, null, null, null, req);

        assertEquals(200, resp.getStatusCode().value());
        assertNotNull(resp.getBody());
        assertTrue(resp.getBody().contains("BROKER_CONNECTED"));
        assertEquals("SUCCESS", acc.getLastLoginStatus());
    }

    @Test
    @DisplayName("BrokerLoginService.getIpConfig never saves AUTO or WITHOUT_IP as DB pool entries")
    void testBrokerLoginServiceSanitizesNonIpStrings() {
        BrokerLoginService svc = new BrokerLoginService();
        PyBrokerIpConfigRepository ipRepo = mock(PyBrokerIpConfigRepository.class);
        PyBrokerIpConfigEntity primary = new PyBrokerIpConfigEntity();
        primary.setIpAddress("200.97.177.140");
        primary.setPortNo(8082);
        when(ipRepo.findByIpAddress("200.97.177.140")).thenReturn(Optional.of(primary));
        ReflectionTestUtils.setField(svc, "pyBrokerIpConfigRepository", ipRepo);
        ReflectionTestUtils.setField(svc, "zerodhaClient", zerodhaClient);

        DematAccountAddRequest req = new DematAccountAddRequest();
        req.setBrokerType(BrokerType.ZERODHA);
        req.setClientId("ZR1");
        req.setIp("WITHOUT_IP");
        req.setTwoFa("tok1");
        req.setApiKey("k");
        req.setApiSecretKey("s");
        when(zerodhaClient.login("http://200.97.177.140:8082", "ZR1", "k", "s", "tok1"))
                .thenReturn(new JSONObject().put("status", true).put("accessToken", "AT1"));

        JSONObject out = svc.login(req);
        assertEquals("AT1", out.optString("accessToken"));
        verify(ipRepo, never()).save(any());
    }
}
