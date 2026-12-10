package com.py.ipconfig.entity;

import com.py.common.enums.BrokerType;
import jakarta.persistence.*;
import lombok.Data;

import java.time.LocalDateTime;

@Entity
@Table(
        name = "py_broker_ip_allocation",
        uniqueConstraints = {
                @UniqueConstraint(name = "uk_broker_ip_alloc_conn", columnNames = {"broker_type", "connection_key"})
        }
)
@Data
public class PyBrokerIpAllocationEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Enumerated(EnumType.STRING)
    @Column(name = "broker_type", nullable = false, length = 40)
    private BrokerType brokerType;

    @Column(name = "connection_key", nullable = false, length = 128)
    private String connectionKey;

    @Column(name = "client_id", length = 100)
    private String clientId;

    @Column(name = "broker_account_id")
    private Long brokerAccountId;

    @Column(name = "sequence_number", nullable = false)
    private Long sequenceNumber;

    @Column(name = "proxy_config_id")
    private Long proxyConfigId;

    @Column(name = "proxy_ip", nullable = false, length = 64)
    private String proxyIp;

    @Column(name = "proxy_port")
    private Integer proxyPort;

    @Column(name = "verified_exit_ip", length = 64)
    private String verifiedExitIp;

    @Column(name = "whitelist_ip", length = 64)
    private String whitelistIp;

    @Column(name = "exclusive_required", nullable = false)
    private Boolean exclusiveRequired = Boolean.TRUE;

    @Column(name = "whitelist_compatible")
    private Boolean whitelistCompatible;

    @Column(name = "verification_message", length = 500)
    private String verificationMessage;

    @Column(name = "active", nullable = false)
    private Boolean active = Boolean.TRUE;

    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;

    @Column(name = "updated_at")
    private LocalDateTime updatedAt;

    @Column(name = "last_assigned_at")
    private LocalDateTime lastAssignedAt;

    @PrePersist
    protected void onCreate() {
        LocalDateTime now = LocalDateTime.now();
        this.createdAt = now;
        this.updatedAt = now;
        if (this.lastAssignedAt == null) {
            this.lastAssignedAt = now;
        }
    }

    @PreUpdate
    protected void onUpdate() {
        this.updatedAt = LocalDateTime.now();
    }
}
