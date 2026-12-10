package com.py.ipconfig.repository;

import com.py.common.enums.BrokerType;
import com.py.ipconfig.entity.PyBrokerIpCounterEntity;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface PyBrokerIpCounterRepository extends JpaRepository<PyBrokerIpCounterEntity, Long> {
    Optional<PyBrokerIpCounterEntity> findByBrokerType(BrokerType brokerType);
    List<PyBrokerIpCounterEntity> findAllByOrderByBrokerTypeAsc();
}
