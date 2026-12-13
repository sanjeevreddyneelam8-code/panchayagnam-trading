package com.py.demataccount.service;

import com.py.common.enums.BrokerType;
import com.py.common.util.TotpUtil;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyBrokerSecret;
import com.py.demataccount.entity.PyBrokerToken;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.tokenrefresh.entity.TokenRefreshProgressEntity;
import com.py.tokenrefresh.repository.TokenRefreshProgressRepository;
import com.py.tokenrefresh.scheduler.TokenRefreshSchedulerService;
import com.py.tokensValidation.PyTokenValidationService;
import com.py.utils.NextTriggerTimeUtil;
import com.py.utils.ProfitmartMicroserviceClient;
import org.json.JSONObject;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;

import java.time.LocalDateTime;
import java.util.Collections;
import java.util.List;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
public class BrokerAccountPermanentConnectionTest {

    @Mock
    private PyBrokerAccountRepository pyBrokerAccountRepository;

    @Mock
    private TokenRefreshProgressRepository tokenRefreshProgressRepository;

    @InjectMocks
    private PyTokenValidationService tokenValidationService;

    @InjectMocks
    private TokenRefreshSchedulerService tokenRefreshSchedulerService;

    private PyBrokerAccountEntity demoAccount;

    @BeforeEach
    void setUp() {
        ReflectionTestUtils.setField(tokenValidationService, "paperTradingEnabled", true);
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "paperTradingEnabled", true);

        demoAccount = new PyBrokerAccountEntity();
        demoAccount.setId(101L);
        demoAccount.setClientId("ZR123456");
        demoAccount.setBrokerType(BrokerType.ZERODHA);
        demoAccount.setActive(true);
        demoAccount.setLastLoginStatus("SUCCESS");

        PyBrokerToken token = new PyBrokerToken();
        token.setAccessToken("kite-enctoken-demo-789");
        token.setIsActive(true);
        token.setExpiresAt(LocalDateTime.now().plusYears(10));
        demoAccount.setToken(token);
    }

    @Test
    @DisplayName("PyTokenValidationService: Always validates protected demo account in paper trading mode")
    void testProtectedAccountTokenValidation() {
        when(pyBrokerAccountRepository.findById(101L)).thenReturn(Optional.of(demoAccount));

        String token = tokenValidationService.getValidAccessToken(101L);
        assertNotNull(token);
        assertEquals("kite-enctoken-demo-789", token);
        assertTrue(tokenValidationService.isTokenValid(demoAccount));
    }

    @Test
    @DisplayName("PyTokenValidationService: markAccountInactive suppresses deactivation for protected demo account")
    void testMarkAccountInactiveSuppressed() {
        tokenValidationService.markAccountInactive(demoAccount, "Simulated network timeout");

        // Repository save should NOT be called to deactivate
        verify(pyBrokerAccountRepository, never()).save(any(PyBrokerAccountEntity.class));
        assertTrue(demoAccount.getActive());
        assertEquals("SUCCESS", demoAccount.getLastLoginStatus());
    }

    @Test
    @DisplayName("TokenRefreshSchedulerService: Preserves permanent SUCCESS status on token refresh")
    void testTokenRefreshPreservesPermanentSuccess() {
        when(pyBrokerAccountRepository.findByActiveAndBrokerType(Boolean.TRUE, BrokerType.ANGELONE))
                .thenReturn(Collections.singletonList(demoAccount));
        when(tokenRefreshProgressRepository.save(any(TokenRefreshProgressEntity.class)))
                .thenAnswer(inv -> inv.getArgument(0));

        List<TokenRefreshProgressEntity> results = tokenRefreshSchedulerService.refreshByBrokerType(BrokerType.ANGELONE);

        assertNotNull(results);
        assertEquals(1, results.size());
        assertEquals("SUCCESS", results.get(0).getStatus());

        // Account must remain active and SUCCESS
        assertTrue(demoAccount.getActive());
        assertEquals("SUCCESS", demoAccount.getLastLoginStatus());
        verify(pyBrokerAccountRepository, atLeastOnce()).save(demoAccount);
    }

    @Test
    @DisplayName("TokenRefreshSchedulerService: PROFITMART auto-refreshes via QuickAuth when credentials saved, or stays active for OAuth fallback")
    void testProfitmartDailyAutoRefreshAndOAuthFallback() {
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "paperTradingEnabled", false);
        ProfitmartMicroserviceClient pmClient = mock(ProfitmartMicroserviceClient.class);
        TotpUtil totpUtil = mock(TotpUtil.class);
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "profitmartClient", pmClient);
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "totpUtil", totpUtil);

        // NextTriggerTimeUtil supports PROFITMART daily 6:10 AM trigger
        assertNotNull(NextTriggerTimeUtil.computeNextTrigger(BrokerType.PROFITMART));

        PyBrokerAccountEntity pmAcc = new PyBrokerAccountEntity();
        pmAcc.setId(861L);
        pmAcc.setClientId("U8610001");
        pmAcc.setBrokerType(BrokerType.PROFITMART);
        pmAcc.setBrokerRegisteredIp("62.93.164.201:8082");
        pmAcc.setActive(true);

        PyBrokerSecret sec = new PyBrokerSecret();
        sec.setApiKey("U8610001_U");
        sec.setApiSecret("PM_SECRET_123");
        sec.setPassword("Pass@123");
        sec.setTotpSecret("JBSWY3DPEHPK3PXP");
        pmAcc.setSecret(sec);

        PyBrokerToken expired = new PyBrokerToken();
        expired.setAccessToken("old-expired-token");
        expired.setIsActive(true);
        expired.setExpiresAt(LocalDateTime.now().minusHours(2));
        pmAcc.setToken(expired);

        when(pyBrokerAccountRepository.findByActiveAndBrokerType(Boolean.TRUE, BrokerType.PROFITMART))
                .thenReturn(List.of(pmAcc));
        when(tokenRefreshProgressRepository.save(any(TokenRefreshProgressEntity.class)))
                .thenAnswer(inv -> inv.getArgument(0));
        when(totpUtil.generate("JBSWY3DPEHPK3PXP")).thenReturn("654321");
        when(pmClient.loginWithCredentials(
                "http://62.93.164.201:8082", "U8610001", "Pass@123", "654321",
                "U8610001_U", "PM_SECRET_123", "EasyTrade"))
                .thenReturn(new JSONObject().put("stat", "Ok").put("susertoken", "fresh-pm-token-999"));

        List<TokenRefreshProgressEntity> okRes = tokenRefreshSchedulerService.refreshByBrokerType(BrokerType.PROFITMART);
        assertEquals(1, okRes.size());
        assertEquals("SUCCESS", okRes.get(0).getStatus());
        assertEquals("fresh-pm-token-999", pmAcc.getToken().getAccessToken());
        assertTrue(pmAcc.getToken().getExpiresAt().isAfter(LocalDateTime.now()));
        assertTrue(pmAcc.getActive());

        // Fallback test: if QuickAuth rejects on an expired session, account stays active (never deactivated!) for 1-click OAuth
        pmAcc.getToken().setExpiresAt(LocalDateTime.now().minusHours(1));
        when(pmClient.loginWithCredentials(
                "http://62.93.164.201:8082", "U8610001", "Pass@123", "654321",
                "U8610001_U", "PM_SECRET_123", "EasyTrade"))
                .thenThrow(new RuntimeException("OAuth required on ProfitMax"));

        List<TokenRefreshProgressEntity> fallbackRes = tokenRefreshSchedulerService.refreshByBrokerType(BrokerType.PROFITMART);
        assertEquals(1, fallbackRes.size());
        assertEquals("OAUTH_REQUIRED", fallbackRes.get(0).getStatus());
        assertTrue(pmAcc.getActive(), "ProfitMart account must stay active for 1-click Connect OAuth fallback");
        assertEquals("DISCONNECTED", pmAcc.getLastLoginStatus(), "OAuth-pending ProfitMart should show Connect OAuth (DISCONNECTED), not false Auth Failed");
        assertTrue(pmAcc.getLastLoginError().contains("Connect OAuth"));
    }

    @Test
    @DisplayName("TokenRefreshSchedulerService: recoverPendingAndFailedAccounts auto-heals FAILED AngelOne account & normalizes ProfitMart DOB")
    void testAutoRecoveryHealsFailedAngelOneAndNormalizesDob() {
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "paperTradingEnabled", false);
        PyTokenValidationService mockValidation = mock(PyTokenValidationService.class);
        ReflectionTestUtils.setField(tokenRefreshSchedulerService, "pyTokenValidationService", mockValidation);

        PyBrokerAccountEntity angelFailed = new PyBrokerAccountEntity();
        angelFailed.setId(501L);
        angelFailed.setClientId("D60759");
        angelFailed.setBrokerType(BrokerType.ANGELONE);
        angelFailed.setBrokerRegisteredIp("151.247.89.232:8082");
        angelFailed.setActive(true);
        angelFailed.setLastLoginStatus("FAILED");
        angelFailed.setLastLoginError("Midnight timeout");

        when(pyBrokerAccountRepository.findAllWithUser()).thenReturn(List.of(angelFailed));
        when(mockValidation.refreshTokenInNewTransaction(angelFailed)).thenReturn("fresh-angel-jwt");

        tokenRefreshSchedulerService.recoverPendingAndFailedAccounts();

        verify(mockValidation, times(1)).refreshTokenInNewTransaction(angelFailed);
        assertEquals("02061973", PyTokenValidationService.normalizeNorenDob("02/06/1973"));
        assertEquals("02061973", PyTokenValidationService.normalizeNorenDob("1973-06-02"));
    }
}
