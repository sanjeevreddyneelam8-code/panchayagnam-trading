package com.py.wallet.repository;

import com.py.wallet.entity.PyWalletRechargeRequestEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface PyWalletRechargeRequestRepository extends JpaRepository<PyWalletRechargeRequestEntity, Long> {
    List<PyWalletRechargeRequestEntity> findByPyUserIdOrderByCreatedAtDesc(Long pyUserId);
    List<PyWalletRechargeRequestEntity> findByPyUserIdAndStatusOrderByCreatedAtDesc(Long pyUserId, String status);
    List<PyWalletRechargeRequestEntity> findAllByOrderByCreatedAtDesc();
    List<PyWalletRechargeRequestEntity> findTop10ByStatusOrderByCreatedAtDesc(String status);
    long countByStatus(String status);
    boolean existsByUtrIgnoreCaseAndStatusNot(String utr, String status);
}
