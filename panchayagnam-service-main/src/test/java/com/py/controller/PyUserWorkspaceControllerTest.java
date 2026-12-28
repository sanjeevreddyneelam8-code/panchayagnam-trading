package com.py.controller;

import com.py.entity.PyUser;
import com.py.entity.PyUserAlgoWorkspace;
import com.py.repo.PyUserAlgoWorkspaceRepository;
import com.py.wallet.service.PyWalletService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class PyUserWorkspaceControllerTest {

    private PyWalletService walletService;
    private PyUserAlgoWorkspaceRepository workspaceRepository;
    private PyUserWorkspaceController controller;

    @BeforeEach
    void setUp() {
        walletService = mock(PyWalletService.class);
        workspaceRepository = mock(PyUserAlgoWorkspaceRepository.class);
        controller = new PyUserWorkspaceController();
        ReflectionTestUtils.setField(controller, "walletService", walletService);
        ReflectionTestUtils.setField(controller, "workspaceRepository", workspaceRepository);
    }

    @Test
    void rejectsUnauthenticatedRequests() {
        when(walletService.resolveAuthenticatedUser()).thenReturn(null);
        ResponseEntity<?> getResp = controller.getAlgoWorkspaceState();
        ResponseEntity<?> putResp = controller.saveAlgoWorkspaceState(Map.of("updatedAtMs", 100L));
        assertEquals(HttpStatus.UNAUTHORIZED, getResp.getStatusCode());
        assertEquals(HttpStatus.UNAUTHORIZED, putResp.getStatusCode());
    }

    @Test
    void savesAndReturnsUserWorkspaceWithStalenessAndForceResetChecks() {
        PyUser u = new PyUser();
        u.setId(42L);
        when(walletService.resolveAuthenticatedUser()).thenReturn(u);

        PyUserAlgoWorkspace existing = new PyUserAlgoWorkspace();
        existing.setPyUserId(42L);
        existing.setUpdatedAtMs(500L);
        existing.setStateJson("{\"paperOrders\":\"[1]\",\"updatedAtMs\":500}");
        when(workspaceRepository.findById(42L)).thenReturn(Optional.of(existing));

        // Stale write ignored unless forceReset=true
        ResponseEntity<?> staleResp = controller.saveAlgoWorkspaceState(Map.of("updatedAtMs", 400L, "paperOrders", "[]"));
        assertEquals(HttpStatus.OK, staleResp.getStatusCode());
        assertEquals(Boolean.TRUE, ((Map<?, ?>) staleResp.getBody()).get("ignoredStale"));
        verify(workspaceRepository, never()).save(any());

        // forceReset=true overrides even older timestamp cleanly
        ResponseEntity<?> resetResp = controller.saveAlgoWorkspaceState(Map.of(
                "updatedAtMs", 450L,
                "forceReset", true,
                "paperOrders", "[]"
        ));
        assertEquals(HttpStatus.OK, resetResp.getStatusCode());
        verify(workspaceRepository, times(1)).save(any());
    }
}
