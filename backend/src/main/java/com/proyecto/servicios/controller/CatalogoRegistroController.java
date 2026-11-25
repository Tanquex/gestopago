package com.proyecto.servicios.controller;

import com.proyecto.servicios.service.CatalogoRegistroService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/v1/catalogos-registro")
@Tag(name = "Catálogos de Registro", description = "APIs reales externas (INEGI, Zippopotam, ESCO, Clearbit) para formularios de domicilio y perfil")
public class CatalogoRegistroController {

    private final CatalogoRegistroService service;

    public CatalogoRegistroController(CatalogoRegistroService service) {
        this.service = service;
    }

    @GetMapping(value = "/estados", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Estados de México desde INEGI")
    public ResponseEntity<List<Map<String, String>>> estados() {
        return ResponseEntity.ok(service.obtenerEstados());
    }

    @GetMapping(value = "/municipios/{cveEstado}", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Municipios y alcaldías desde INEGI por clave de estado")
    public ResponseEntity<List<Map<String, String>>> municipios(@PathVariable("cveEstado") String cveEstado) {
        return ResponseEntity.ok(service.obtenerMunicipios(cveEstado));
    }

    @GetMapping(value = "/colonias/{cveEstado}/{cveMunicipio}", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Colonias / asentamientos desde INEGI por estado y municipio")
    public ResponseEntity<List<Map<String, String>>> colonias(
            @PathVariable("cveEstado") String cveEstado,
            @PathVariable("cveMunicipio") String cveMunicipio) {
        return ResponseEntity.ok(service.obtenerColonias(cveEstado, cveMunicipio));
    }

    @GetMapping(value = "/codigo-postal/{cp}", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Búsqueda de código postal en Zippopotam MX cruzada con INEGI")
    public ResponseEntity<Map<String, Object>> codigoPostal(@PathVariable("cp") String cp) {
        return ResponseEntity.ok(service.consultarCodigoPostal(cp));
    }

    @GetMapping(value = "/ocupaciones", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Catálogo real de ocupaciones en español desde la API oficial ESCO")
    public ResponseEntity<List<Map<String, String>>> ocupaciones(
            @RequestParam(value = "q", required = false, defaultValue = "") String query) {
        return ResponseEntity.ok(service.buscarOcupaciones(query));
    }

    @GetMapping(value = "/empresas", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Sugerencias de empresas desde catálogo persistente + Clearbit Autocomplete API")
    public ResponseEntity<List<Map<String, String>>> empresas(
            @RequestParam(value = "q", required = false, defaultValue = "") String query) {
        return ResponseEntity.ok(service.buscarEmpresas(query));
    }

    @PostMapping(value = "/empresas", consumes = MediaType.APPLICATION_JSON_VALUE, produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Registrar una empresa personalizada en el catálogo persistente")
    public ResponseEntity<Map<String, String>> agregarEmpresa(@RequestBody Map<String, String> body) {
        String nombre = body != null ? body.get("nombre") : null;
        String dominio = body != null ? body.get("dominio") : null;
        return ResponseEntity.status(HttpStatus.CREATED).body(service.registrarEmpresaPersonalizada(nombre, dominio));
    }
}
