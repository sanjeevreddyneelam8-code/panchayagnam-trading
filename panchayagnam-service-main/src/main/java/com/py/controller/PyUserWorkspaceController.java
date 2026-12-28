package com.py.controller;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.py.common.dto.ApiResponse;
import com.py.entity.PyUser;
import com.py.entity.PyUserAlgoWorkspace;
import com.py.repo.PyUserAlgoWorkspaceRepository;
import com.py.wallet.service.PyWalletService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/user")
public class PyUserWorkspaceController {

    private static final ObjectMapper MAPPER = new ObjectMapper();

    @Autowired
    private PyWalletService walletService;

    @Autowired
    private PyUserAlgoWorkspaceRepository workspaceRepository;

    @GetMapping("/algo-state")
    public ResponseEntity<?> getAlgoWorkspaceState() {
        PyUser user = walletService.resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        PyUserAlgoWorkspace ws = workspaceRepository.findById(user.getId()).orElse(null);
        Map<String, Object> state = new LinkedHashMap<>();
        long updatedAtMs = 0L;
        if (ws != null) {
            updatedAtMs = ws.getUpdatedAtMs() != null ? ws.getUpdatedAtMs() : 0L;
            if (ws.getStateJson() != null && !ws.getStateJson().isBlank()) {
                try {
                    state = MAPPER.readValue(ws.getStateJson(), new TypeReference<>() {});
                } catch (Exception ignored) {
                }
            }
        }
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("status", "SUCCESS");
        payload.put("userId", user.getId());
        payload.put("updatedAtMs", updatedAtMs);
        payload.put("state", state);
        return ResponseEntity.ok(payload);
    }

    @PutMapping("/algo-state")
    public ResponseEntity<?> saveAlgoWorkspaceState(@RequestBody Map<String, Object> body) {
        PyUser user = walletService.resolveAuthenticatedUser();
        if (user == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiResponse.error(401, "Authentication required"));
        }
        if (body == null) {
            return ResponseEntity.badRequest().body(ApiResponse.error(400, "Payload required"));
        }
        long incomingTs = (body.get("updatedAtMs") instanceof Number n)
                ? n.longValue()
                : System.currentTimeMillis();

        PyUserAlgoWorkspace existing = workspaceRepository.findById(user.getId()).orElse(null);
        long existingTs = (existing != null && existing.getUpdatedAtMs() != null)
                ? existing.getUpdatedAtMs()
                : 0L;
        boolean forceReset = Boolean.TRUE.equals(body.get("forceReset"));
        if (!forceReset && existingTs > incomingTs) {
            Map<String, Object> skipped = new LinkedHashMap<>();
            skipped.put("status", "SUCCESS");
            skipped.put("ignoredStale", true);
            skipped.put("updatedAtMs", existingTs);
            return ResponseEntity.ok(skipped);
        }

        Map<String, Object> cleanState = new LinkedHashMap<>(body);
        cleanState.remove("forceReset");
        cleanState.put("updatedAtMs", incomingTs);

        PyUserAlgoWorkspace target = existing != null ? existing : new PyUserAlgoWorkspace();
        target.setPyUserId(user.getId());
        target.setUpdatedAtMs(incomingTs);
        try {
            target.setStateJson(MAPPER.writeValueAsString(cleanState));
        } catch (Exception e) {
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(ApiResponse.error(500, "Failed to serialize state"));
        }
        workspaceRepository.save(target);

        Map<String, Object> ok = new LinkedHashMap<>();
        ok.put("status", "SUCCESS");
        ok.put("userId", user.getId());
        ok.put("updatedAtMs", incomingTs);
        return ResponseEntity.ok(ok);
    }
}
