package com.py.ipconfig.entity;

import jakarta.persistence.*;
import lombok.Data;

import java.time.LocalDateTime;

@Entity
@Table(name = "py_broker_ip_config")
@Data
public class PyBrokerIpConfigEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "ip_address", nullable = false, unique = true)
    private String ipAddress;

    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;

    @Column(name = "port_no", nullable = true)
    private Integer portNo;

    @Column(name = "proxy_port", nullable = true)
    private Integer proxyPort;

    @Column(name = "proxy_username", nullable = true, length = 160)
    private String proxyUsername;

    @Column(name = "proxy_password", nullable = true, length = 255)
    private String proxyPassword;

    @Column(name = "proxy_type", nullable = true, length = 16)
    private String proxyType;

    @Column(name = "updated_at")
    private LocalDateTime updatedAt;

    @PrePersist
    protected void onCreate() {
        setCreatedAt(LocalDateTime.now());
        setUpdatedAt(LocalDateTime.now());
    }

    @PreUpdate
    protected void onUpdate() {
        setUpdatedAt(LocalDateTime.now());
    }


}
