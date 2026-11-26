package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.CatalogoEmpresa;
import com.proyecto.servicios.repositorys.cliente.CatalogoEmpresaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.web.client.RestTemplate;

import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class CatalogoRegistroServiceTest {

    @Mock
    private RestTemplate restTemplate;

    @Mock
    private CatalogoEmpresaRepository catalogoEmpresaRepository;

    private CatalogoRegistroService service;

    @BeforeEach
    void setUp() {
        service = new CatalogoRegistroService(restTemplate, new ObjectMapper(), catalogoEmpresaRepository);
    }

    @Test
    @DisplayName("Consulta estados y municipios reales de INEGI y cruza CP Zippopotam normalizando CDMX")
    void inegiYZippopotam() {
        when(restTemplate.getForObject("https://gaia.inegi.org.mx/wscatgeo/mgee/", String.class))
                .thenReturn("{\"datos\":[{\"cve_agee\":\"09\",\"nom_agee\":\"Ciudad de México\"}]}");
        when(restTemplate.getForObject("https://gaia.inegi.org.mx/wscatgeo/mgem/{cveEstado}", String.class, "09"))
                .thenReturn("{\"datos\":[{\"cve_agem\":\"015\",\"nom_agem\":\"Cuauhtémoc\"}]}");
        when(restTemplate.getForObject("https://gaia.inegi.org.mx/wscatgeo/asentamientos/{cveEstado}/{cveMunicipio}", String.class, "09", "015"))
                .thenReturn("{\"datos\":[{\"nom_asen\":\"JUÁREZ\",\"tipo_asen\":\"COLONIA\"}]}");
        when(restTemplate.getForObject("https://apicp.softfortoday.com/api/v1/codigos_postales/{cp}", String.class, "06600"))
                .thenReturn("{\"mensaje\":\"OK\",\"respuesta\":{\"codigos_postales\":[{\"codigo_postal\":\"06600\",\"asentamiento\":\"Juárez\",\"municipio\":\"Cuauhtémoc\",\"estado\":\"Ciudad de México\"}]}}");

        List<Map<String, String>> estados = service.obtenerEstados();
        assertEquals(1, estados.size());
        assertEquals("09", estados.get(0).get("clave"));

        Map<String, Object> cpRes = service.consultarCodigoPostal("06600");
        assertEquals(true, cpRes.get("encontrado"));
        assertEquals("Ciudad de México", cpRes.get("estado"));
        assertEquals("09", cpRes.get("cveEstado"));
        assertEquals("Cuauhtémoc", cpRes.get("municipio"));
        assertEquals("015", cpRes.get("cveMunicipio"));

        List<Map<String, String>> colonias = service.obtenerColonias("09", "015");
        assertEquals("Juárez", colonias.get(0).get("nombre"));
    }

    @Test
    @DisplayName("Parsea ocupaciones ESCO y empresas Clearbit filtrando XSS")
    void escoYClearbit() {
        when(restTemplate.getForObject(anyString(), eq(String.class)))
                .thenReturn("{\"_embedded\":{\"results\":[{\"title\":\"ingeniero de software\"},{\"title\":\"<script>alert(1)</script>\"}]}}")
                .thenReturn("[{\"name\":\"BBVA México\",\"domain\":\"bbva.mx\"},{\"name\":\"<img src=x onerror=alert(1)>\",\"domain\":\"evil.com\"}]");

        List<Map<String, String>> occ = service.buscarOcupaciones("ingeniero");
        assertEquals(1, occ.size());
        assertEquals("Ingeniero de software", occ.get(0).get("nombre"));

        when(catalogoEmpresaRepository.findTop20ByNombreNormalizadoContainingOrderByNombreAsc("bbva"))
                .thenReturn(List.of(CatalogoEmpresa.builder().nombre("BBVA Custom").dominio("Catálogo comunidad").build()));

        List<Map<String, String>> emp = service.buscarEmpresas("bbva");
        assertEquals(2, emp.size());
        assertEquals("BBVA Custom", emp.get(0).get("nombre"));
        assertEquals("BBVA México", emp.get(1).get("nombre"));
    }

    @Test
    @DisplayName("Registra empresa personalizada en PostgreSQL evitando duplicados por acentos/mayúsculas")
    void registrarEmpresaPersonalizada() {
        when(catalogoEmpresaRepository.findByNombreNormalizado("mi pyme mx")).thenReturn(Optional.empty());
        when(catalogoEmpresaRepository.save(any(CatalogoEmpresa.class))).thenAnswer(inv -> inv.getArgument(0));

        Map<String, String> created = service.registrarEmpresaPersonalizada("Mi PyME MX", null);
        assertEquals("Mi PyME MX", created.get("nombre"));
        assertEquals("USUARIO", created.get("origen"));
    }
}
