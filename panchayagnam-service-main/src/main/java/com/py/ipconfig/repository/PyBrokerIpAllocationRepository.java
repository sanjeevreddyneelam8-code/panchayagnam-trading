package com.py.ipconfig.repository;

import com.py.common.enums.BrokerType;
import com.py.ipconfig.entity.PyBrokerIpAllocationEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PyBrokerIpAllocationRepository extends JpaRepository<PyBrokerIpAllocationEntity, Long> {
    Optional<PyBrokerIpAllocationEntity> findByBrokerTypeAndConnectionKey(BrokerType brokerType, String connectionKey);
    List<PyBrokerIpAllocationEntity> findByBrokerTypeAndActiveTrueOrderBySequenceNumberAsc(BrokerType brokerType);
    List<PyBrokerIpAllocationEntity> findByBrokerTypeOrderBySequenceNumberAsc(BrokerType brokerType);
    List<PyBrokerIpAllocationEntity> findByActiveTrueOrderByBrokerTypeAscSequenceNumberAsc();
    List<PyBrokerIpAllocationEntity> findAllByOrderByBrokerTypeAscSequenceNumberAsc();
    List<PyBrokerIpAllocationEntity> findByVerifiedExitIpAndActiveTrue(String verifiedExitIp);
}
