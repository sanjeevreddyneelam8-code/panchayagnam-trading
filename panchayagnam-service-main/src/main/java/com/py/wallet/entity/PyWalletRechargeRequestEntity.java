package com.py.wallet.entity;

import jakarta.persistence.*;
import lombok.Data;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

@Entity
@Table(name = "py_wallet_recharge_requests", indexes = {
        @Index(name = "idx_recharge_user", columnList = "py_user_id"),
        @Index(name = "idx_recharge_status", columnList = "status"),
        @Index(name = "idx_recharge_utr", columnList = "utr")
})
@Data
public class PyWalletRechargeRequestEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "py_user_id", nullable = false)
    private Long pyUserId;

    @Column(name = "user_full_name", length = 120)
    private String userFullName;

    @Column(name = "user_phone", length = 20)
    private String userPhone;

    @Column(name = "amount", nullable = false)
    private Double amount;

    @Column(name = "method", length = 60)
    private String method = "PhonePe UPI QR";

    @Column(name = "utr", nullable = false, length = 80)
    private String utr;

    @Column(name = "status", nullable = false, length = 20)
    private String status = "PENDING"; // PENDING, APPROVED, REJECTED

    @Column(name = "admin_remarks", length = 250)
    private String adminRemarks;

    @Column(name = "reviewed_by")
    private Long reviewedBy;

    @Column(name = "reviewed_at")
    private LocalDateTime reviewedAt;

    @CreationTimestamp
    @Column(name = "created_at", updatable = false)
    private LocalDateTime createdAt;
}
