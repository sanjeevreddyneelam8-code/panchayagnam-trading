package com.py.wallet.entity;

import jakarta.persistence.*;
import lombok.Data;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

@Entity
@Table(name = "py_wallet_transactions", indexes = {
        @Index(name = "idx_wallet_txn_user", columnList = "py_user_id")
})
@Data
public class PyWalletTransactionEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "py_user_id", nullable = false)
    private Long pyUserId;

    @Column(name = "title", nullable = false, length = 200)
    private String title;

    @Column(name = "type", nullable = false, length = 16)
    private String type; // CREDIT or DEBIT

    @Column(name = "amount", nullable = false)
    private Double amount;

    @Column(name = "balance_after", nullable = false)
    private Double balanceAfter;

    @Column(name = "reference_id", length = 100)
    private String referenceId;

    @Column(name = "assigned_ip", length = 64)
    private String assignedIp;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
