package com.py.demataccount;

import com.py.common.dto.ApiResponse;
import com.py.common.enums.BrokerType;
import com.py.controller.PyBrokerController;
import com.py.controller.utils.ControllerResponseBuilder;
import com.py.demataccount.dto.DematAccountFetchResponse;
import com.py.demataccount.entity.PyBrokerAccountEntity;
import com.py.demataccount.entity.PyCopyTradingChildAccountEntity;
import com.py.demataccount.repository.PyBrokerAccountRepository;
import com.py.demataccount.repository.PyCopyTradingChildAccountRepository;
import com.py.demataccount.service.LiveHoldingsWebSocketManager;
import com.py.demataccount.service.PyBrokerAccountService;
import com.py.demataccount.service.impl.PyBrokerAccountServiceImpl;
import com.py.easytrade.dto.IndividualOrderRequest;
import com.py.entity.PyUser;
import com.py.repo.PyUserRepository;
import com.py.service.impl.MasterMobileCopyTradingService;
import com.py.trading.service.OrderIdempotencyService;
import com.py.trading.service.PaperTradingEngine;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.Spy;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
public class CrossLoginIsolationTest {

    @Mock
    private PyBrokerAccountService pyBrokerAccountService;
    @Mock
    private LiveHoldingsWebSocketManager liveHoldingsWebSocketManager;
    @Spy
    private ControllerResponseBuilder responseBuilder = new ControllerResponseBuilder();
    @Mock
    private OrderIdempotencyService orderIdempotencyService;
    @Mock
    private PaperTradingEngine paperTradingEngine;
    @Mock
    private PyUserRepository pyUserRepository;
    @Mock
    private PyBrokerAccountRepository pyBrokerAccountRepository;
    @Mock
    private PyCopyTradingChildAccountRepository childAccountRepository;

    @InjectMocks
    private PyBrokerController pyBrokerController;

    private PyUser owner;
    private PyUser clientB;
    private PyBrokerAccountEntity ownerAcc;
    private PyBrokerAccountEntity clientBAcc;

    @BeforeEach
    void setUp() {
        SecurityContextHolder.clearContext();

        owner = new PyUser();
        owner.setId(1L);
        owner.setPhoneNumber("9999990001");
        owner.setRole(PyUser.Role.SUPER_ADMIN);

        clientB = new PyUser();
        clientB.setId(22L);
        clientB.setPhoneNumber("9888880022");
        clientB.setRole(PyUser.Role.USER);

        ownerAcc = new PyBrokerAccountEntity();
        ownerAcc.setId(10L);
        ownerAcc.setPyUser(owner);
        ownerAcc.setClientId("S559395");
        ownerAcc.setBrokerType(BrokerType.ANGELONE);
        ownerAcc.setActive(true);

        clientBAcc = new PyBrokerAccountEntity();
        clientBAcc.setId(20L);
        clientBAcc.setPyUser(clientB);
        clientBAcc.setClientId("U8610001");
        clientBAcc.setBrokerType(BrokerType.PROFITMART);
        clientBAcc.setActive(true);
    }

    @AfterEach
    void tearDown() {
        SecurityContextHolder.clearContext();
    }

    private void authAsOwner() {
        var auth = new UsernamePasswordAuthenticationToken(
                owner.getPhoneNumber(),
                null,
                List.of(new SimpleGrantedAuthority("ROLE_SUPER_ADMIN")));
        SecurityContextHolder.getContext().setAuthentication(auth);
        lenient().when(pyUserRepository.findByPhoneNumber(owner.getPhoneNumber())).thenReturn(Optional.of(owner));
        lenient().when(pyUserRepository.findById(1L)).thenReturn(Optional.of(owner));
    }

    @Test
    @DisplayName("SUPER_ADMIN fetching own accounts only queries owner pyId and never leaks other clients")
    void testSuperAdminFetchAccountsStrictlyScopedToOwnLogin() {
        PyBrokerAccountServiceImpl svc = new PyBrokerAccountServiceImpl();
        PyBrokerAccountRepository accRepo = mock(PyBrokerAccountRepository.class);
        PyUserRepository userRepo = mock(PyUserRepository.class);
        ReflectionTestUtils.setField(svc, "pyBrokerAccountRepository", accRepo);
        ReflectionTestUtils.setField(svc, "pyUserRepository", userRepo);

        when(userRepo.findById(Long.valueOf(1L))).thenReturn(Optional.of(owner));
        when(accRepo.findByPyUserIdOrderByIsOwnDesc(1L)).thenReturn(List.of(ownerAcc));

        ApiResponse<List<DematAccountFetchResponse>> resp = svc.fetchAccountsByPyId(1L, false);

        assertEquals(200, resp.getStatusCode());
        assertNotNull(resp.getData());
        assertEquals(1, resp.getData().size());
        assertEquals("S559395", resp.getData().get(0).getClientId());
        verify(accRepo, never()).findAllWithUser();
        verify(accRepo).findByPyUserIdOrderByIsOwnDesc(1L);
    }

    @Test
    @DisplayName("SUPER_ADMIN cannot place order or fetch accounts for another login's Demat")
    void testSuperAdminBlockedFromTradingOnClientDemat() {
        authAsOwner();
        when(pyBrokerAccountRepository.findById(20L)).thenReturn(Optional.of(clientBAcc));

        IndividualOrderRequest req = new IndividualOrderRequest();
        req.setAccId(20L);
        req.setTradingSymbol("SBIN-EQ");
        req.setQuantity(1);
        req.setPrice(800.0);

        ResponseEntity<?> buyResp = pyBrokerController.placeIndividualBuy(req, "KEY-ISO-1");
        assertEquals(HttpStatus.FORBIDDEN, buyResp.getStatusCode());
        verify(pyBrokerAccountService, never()).placeIndividualOrder(any(), any());

        ResponseEntity<?> accResp = pyBrokerController.fetchAccountsByPyId(22L);
        assertEquals(HttpStatus.FORBIDDEN, accResp.getStatusCode());
    }

    @Test
    @DisplayName("Copy trading sync and toggle reject foreign clientIds belonging to another login")
    void testCopyTradingSyncAndToggleRejectForeignClient() {
        authAsOwner();
        when(pyBrokerAccountRepository.findByClientIdIgnoreCase("U8610001")).thenReturn(Optional.of(clientBAcc));
        PyCopyTradingChildAccountEntity leakedRow = new PyCopyTradingChildAccountEntity();
        leakedRow.setId(99L);
        leakedRow.setPyUserId(1L);
        leakedRow.setClientId("U8610001");
        when(childAccountRepository.findFirstByPyUserIdAndClientIdIgnoreCase(1L, "U8610001"))
                .thenReturn(Optional.of(leakedRow));
        when(childAccountRepository.findByPyUserIdOrderByCreatedAtAsc(1L)).thenReturn(List.of());

        ResponseEntity<?> syncResp = pyBrokerController.syncCopyTradingChildAccounts(
                List.of(Map.of("clientId", "U8610001", "broker", "PROFITMART", "active", true)),
                1L);
        assertEquals(HttpStatus.OK, syncResp.getStatusCode());
        verify(childAccountRepository).delete(leakedRow);
        verify(childAccountRepository, never()).save(any());

        ResponseEntity<?> toggleResp = pyBrokerController.toggleCopyTradingChildAccount(
                Map.of("clientId", "U8610001", "active", true),
                1L);
        assertEquals(HttpStatus.FORBIDDEN, toggleResp.getStatusCode());
    }

    @Test
    @DisplayName("MasterMobileCopyTradingService startup cleanup removes leaked cross-user child rows")
    void testStartupCleanupDeletesLeakedChildRows() {
        MasterMobileCopyTradingService copySvc = new MasterMobileCopyTradingService();
        PyBrokerAccountRepository accRepo = mock(PyBrokerAccountRepository.class);
        PyCopyTradingChildAccountRepository childRepo = mock(PyCopyTradingChildAccountRepository.class);
        ReflectionTestUtils.setField(copySvc, "pyBrokerAccountRepository", accRepo);
        ReflectionTestUtils.setField(copySvc, "childAccountRepository", childRepo);

        when(accRepo.findAllWithUser()).thenReturn(List.of(ownerAcc, clientBAcc));

        PyCopyTradingChildAccountEntity validOwnChild = new PyCopyTradingChildAccountEntity();
        validOwnChild.setId(1L);
        validOwnChild.setPyUserId(1L);
        validOwnChild.setClientId("S559395");

        PyCopyTradingChildAccountEntity leakedClientChild = new PyCopyTradingChildAccountEntity();
        leakedClientChild.setId(2L);
        leakedClientChild.setPyUserId(1L);
        leakedClientChild.setClientId("U8610001");

        when(childRepo.findAll()).thenReturn(List.of(validOwnChild, leakedClientChild));

        int removed = copySvc.purgeCrossUserChildAccounts();
        assertEquals(1, removed);
        verify(childRepo).deleteAll(List.of(leakedClientChild));
    }
}
