package com.py.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "py_user_algo_workspaces")
public class PyUserAlgoWorkspace {

    @Id
    @Column(name = "py_user_id")
    private Long pyUserId;

    @Column(name = "state_json", columnDefinition = "TEXT")
    private String stateJson;

    @Column(name = "updated_at_ms")
    private Long updatedAtMs;

    public Long getPyUserId() {
        return pyUserId;
    }

    public void setPyUserId(Long pyUserId) {
        this.pyUserId = pyUserId;
    }

    public String getStateJson() {
        return stateJson;
    }

    public void setStateJson(String stateJson) {
        this.stateJson = stateJson;
    }

    public Long getUpdatedAtMs() {
        return updatedAtMs;
    }

    public void setUpdatedAtMs(Long updatedAtMs) {
        this.updatedAtMs = updatedAtMs;
    }
}
