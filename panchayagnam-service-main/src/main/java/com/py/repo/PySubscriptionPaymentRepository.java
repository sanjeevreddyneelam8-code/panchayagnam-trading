package com.py.repo;

import com.py.entity.PySubscriptionPaymentEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface PySubscriptionPaymentRepository extends JpaRepository<PySubscriptionPaymentEntity, Long> {
    List<PySubscriptionPaymentEntity> findByPyUserIdOrderByCreatedAtDesc(Long pyUserId);
    List<PySubscriptionPaymentEntity> findAllByOrderByCreatedAtDesc();
    List<PySubscriptionPaymentEntity> findByStatusOrderByCreatedAtDesc(String status);
    long countByStatus(String status);
    boolean existsByUtrIgnoreCaseAndStatusNot(String utr, String status);
}
