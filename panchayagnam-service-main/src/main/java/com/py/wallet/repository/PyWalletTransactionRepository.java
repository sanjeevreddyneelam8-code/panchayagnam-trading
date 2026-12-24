package com.py.wallet.repository;

import com.py.wallet.entity.PyWalletTransactionEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface PyWalletTransactionRepository extends JpaRepository<PyWalletTransactionEntity, Long> {
    List<PyWalletTransactionEntity> findTop50ByPyUserIdOrderByCreatedAtDesc(Long pyUserId);
    boolean existsByReferenceId(String referenceId);
}
