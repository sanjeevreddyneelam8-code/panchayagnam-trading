package com.py.ipconfig.repository;

import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PyBrokerIpConfigRepository extends JpaRepository<PyBrokerIpConfigEntity, Long> {

    Optional<PyBrokerIpConfigEntity> findByIpAddress(String ipAddress);

    Optional<PyBrokerIpConfigEntity> findFirstByVerifiedExitIp(String verifiedExitIp);

    List<PyBrokerIpConfigEntity> findByVerifiedExitIp(String verifiedExitIp);

    List<PyBrokerIpConfigEntity> findAllByOrderByIdAsc();

}
