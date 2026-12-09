package com.py.entity;

import jakarta.persistence.*;
import lombok.Data;
import org.hibernate.annotations.CreationTimestamp;

import java.time.LocalDateTime;

@Entity
@Table(name = "py_subscription_payments", indexes = {
        @Index(name = "idx_sub_pay_user", columnList = "py_user_id"),
        @Index(name = "idx_sub_pay_status", columnList = "status"),
        @Index(name = "idx_sub_pay_utr", columnList = "utr")
})
@Data
public class PySubscriptionPaymentEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "py_user_id", nullable = false)
    private Long pyUserId;

    @Column(name = "subscription_id")
    private Long subscriptionId;

    @Column(name = "user_full_name", length = 120)
    private String userFullName;

    @Column(name = "user_phone", length = 20)
    private String userPhone;

    @Column(name = "plan_name", length = 80)
    private String planName = "Panchayagnam 30-Day Pro";

    @Column(name = "billing_cycle_days")
    private Integer billingCycleDays = 30;

    @Column(name = "amount", nullable = false)
    private Double amount;

    @Column(name = "method", length = 60)
    private String method = "UPI_UTR";

    @Column(name = "utr", length = 100)
    private String utr;

    /**
     * PAID, PENDING, FAILED
     */
    @Column(name = "status", nullable = false, length = 24)
    private String status = "PENDING";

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
