package com.py.repo;

import com.py.entity.PyUserAlgoWorkspace;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface PyUserAlgoWorkspaceRepository extends JpaRepository<PyUserAlgoWorkspace, Long> {
}
