package com.py.ipconfig.repository;

import com.py.ipconfig.entity.PyBrokerIpConfigEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PyBrokerIpConfigRepository extends JpaRepository<PyBrokerIpConfigEntity, Long> {

    List<PyBrokerIpConfigEntity> findAllByIpAddressOrderByIdAsc(String ipAddress);

    Optional<PyBrokerIpConfigEntity> findFirstByIpAddressOrderByIdAsc(String ipAddress);

    default Optional<PyBrokerIpConfigEntity> findByIpAddress(String ipAddress) {
        return findFirstByIpAddressOrderByIdAsc(ipAddress);
    }

    Optional<PyBrokerIpConfigEntity> findFirstByVerifiedExitIpOrderByIdAsc(String verifiedExitIp);

    default Optional<PyBrokerIpConfigEntity> findFirstByVerifiedExitIp(String verifiedExitIp) {
        return findFirstByVerifiedExitIpOrderByIdAsc(verifiedExitIp);
    }

    List<PyBrokerIpConfigEntity> findByVerifiedExitIp(String verifiedExitIp);

    List<PyBrokerIpConfigEntity> findAllByOrderByIdAsc();

}
