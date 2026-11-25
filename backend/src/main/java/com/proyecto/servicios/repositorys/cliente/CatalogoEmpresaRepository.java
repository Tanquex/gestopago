package com.proyecto.servicios.repositorys.cliente;

import com.proyecto.servicios.entity.cliente.CatalogoEmpresa;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface CatalogoEmpresaRepository extends JpaRepository<CatalogoEmpresa, Long> {

    Optional<CatalogoEmpresa> findByNombreNormalizado(String nombreNormalizado);

    List<CatalogoEmpresa> findTop20ByNombreNormalizadoContainingOrderByNombreAsc(String nombreNormalizado);

    List<CatalogoEmpresa> findTop20ByOrderByFechaCreacionDesc();
}
