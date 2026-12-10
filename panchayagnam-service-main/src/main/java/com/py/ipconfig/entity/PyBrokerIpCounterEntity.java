package com.py.ipconfig.entity;

import com.py.common.enums.BrokerType;
import jakarta.persistence.*;
import lombok.Data;

import java.time.LocalDateTime;

@Entity
@Table(name = "py_broker_ip_counter")
@Data
public class PyBrokerIpCounterEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Enumerated(EnumType.STRING)
    @Column(name = "broker_type", nullable = false, unique = true, length = 40)
    private BrokerType brokerType;

    @Column(name = "last_sequence", nullable = false)
    private Long lastSequence = 0L;

    @Column(name = "updated_at")
    private LocalDateTime updatedAt;

    @PrePersist
    @PreUpdate
    protected void touch() {
        this.updatedAt = LocalDateTime.now();
    }
}
