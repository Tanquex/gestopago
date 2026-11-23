package com.proyecto.servicios.repositorys.cliente;

import com.proyecto.servicios.entity.cliente.SecurityNonce;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface SecurityNonceRepository extends JpaRepository<SecurityNonce, String> {
}
