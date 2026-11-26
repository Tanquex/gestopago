package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.entity.cliente.CatalogoEmpresa;
import com.proyecto.servicios.exception.ValidacionNegocioException;
import com.proyecto.servicios.repositorys.cliente.CatalogoEmpresaRepository;
import com.proyecto.servicios.util.XssSanitizer;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.util.UriComponentsBuilder;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Servicio integrador con caché en memoria para catálogos reales de registro:
 * - Estados, Municipios/Alcaldías y Colonias: INEGI Marco Geoestadístico (gaia.inegi.org.mx)
 * - Códigos Postales México: Zippopotam (api.zippopotam.us/mx)
 * - Ocupaciones oficiales en español: Comisión Europea ESCO API
 * - Empresas reales: Clearbit Company Autocomplete API
 */
@Service
@Slf4j
public class CatalogoRegistroService {

    private static final String INEGI_ESTADOS_URL = "https://gaia.inegi.org.mx/wscatgeo/mgee/";
    private static final String INEGI_MUNICIPIOS_URL = "https://gaia.inegi.org.mx/wscatgeo/mgem/{cveEstado}";
    private static final String INEGI_COLONIAS_URL = "https://gaia.inegi.org.mx/wscatgeo/asentamientos/{cveEstado}/{cveMunicipio}";
    private static final String ZIPPOPOTAM_MX_URL = "https://api.zippopotam.us/mx/{cp}";
    private static final String SEPOMEX_CP_URL = "https://apicp.softfortoday.com/api/v1/codigos_postales/{cp}";
    private static final String NOMINATIM_CP_URL =
            "https://nominatim.openstreetmap.org/search?postalcode={cp}&country=Mexico&format=json&addressdetails=1&limit=1";
    private static final String ESCO_SEARCH_URL = "https://ec.europa.eu/esco/api/search";
    private static final String CLEARBIT_URL = "https://autocomplete.clearbit.com/v1/companies/suggest";

    private final RestTemplate restTemplate;
    private final ObjectMapper objectMapper;
    private final CatalogoEmpresaRepository catalogoEmpresaRepository;

    private final Map<String, List<Map<String, String>>> listCache = new ConcurrentHashMap<>();
    private final Map<String, Map<String, Object>> cpCache = new ConcurrentHashMap<>();

    @Autowired
    public CatalogoRegistroService(ObjectMapper objectMapper,
                                   CatalogoEmpresaRepository catalogoEmpresaRepository) {
        this(crearRestTemplateConTimeout(), objectMapper, catalogoEmpresaRepository);
    }

    CatalogoRegistroService(RestTemplate restTemplate, ObjectMapper objectMapper) {
        this(restTemplate, objectMapper, null);
    }

    CatalogoRegistroService(RestTemplate restTemplate,
                            ObjectMapper objectMapper,
                            CatalogoEmpresaRepository catalogoEmpresaRepository) {
        this.restTemplate = restTemplate;
        this.objectMapper = objectMapper;
        this.catalogoEmpresaRepository = catalogoEmpresaRepository;
    }

    private static RestTemplate crearRestTemplateConTimeout() {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(4500);
        factory.setReadTimeout(6000);
        return new RestTemplate(factory);
    }

    public List<Map<String, String>> obtenerEstados() {
        return listCache.computeIfAbsent("estados", k -> cargarEstadosInegi());
    }

    public List<Map<String, String>> obtenerMunicipios(String cveEstado) {
        String clean = validarClaveNumerica(cveEstado, 2, "clave de estado");
        return listCache.computeIfAbsent("mun:" + clean, k -> cargarMunicipiosInegi(clean));
    }

    public List<Map<String, String>> obtenerColonias(String cveEstado, String cveMunicipio) {
        String cleanEst = validarClaveNumerica(cveEstado, 2, "clave de estado");
        String cleanMun = validarClaveNumerica(cveMunicipio, 3, "clave de municipio");
        return listCache.computeIfAbsent("col:" + cleanEst + ":" + cleanMun, k -> cargarColoniasInegi(cleanEst, cleanMun));
    }

    public Map<String, Object> consultarCodigoPostal(String cp) {
        String cleanCp = cp != null ? cp.trim() : "";
        if (!cleanCp.matches("^\\d{5}$")) {
            return Map.of("encontrado", false, "codigoPostal", cleanCp, "mensaje", "El código postal debe tener 5 dígitos.");
        }
        return cpCache.computeIfAbsent(cleanCp, this::consultarZippopotamConInegi);
    }

    public List<Map<String, String>> buscarOcupaciones(String query) {
        String clean = XssSanitizer.validarSinXss(query != null ? query : "", "ocupacion").trim();
        if (clean.length() < 2) {
            return listCache.computeIfAbsent("occ:default", k -> cargarOcupacionesIniciales());
        }
        String cacheKey = "occ:" + clean.toLowerCase(Locale.ROOT);
        return listCache.computeIfAbsent(cacheKey, k -> consultarEscoOcupaciones(clean, 25));
    }

    public List<Map<String, String>> buscarEmpresas(String query) {
        String clean = XssSanitizer.validarSinXss(query != null ? query : "", "empresa").trim();

        Set<String> seen = new LinkedHashSet<>();
        List<Map<String, String>> combined = new ArrayList<>();

        if (catalogoEmpresaRepository != null) {
            List<CatalogoEmpresa> guardadas = clean.length() < 2
                    ? catalogoEmpresaRepository.findTop20ByOrderByFechaCreacionDesc()
                    : catalogoEmpresaRepository.findTop20ByNombreNormalizadoContainingOrderByNombreAsc(sinAcentos(clean));
            for (CatalogoEmpresa emp : guardadas) {
                String nom = emp.getNombre() != null ? emp.getNombre().trim() : "";
                if (!nom.isBlank() && !XssSanitizer.containsXss(nom) && seen.add(nom.toLowerCase(Locale.ROOT))) {
                    String dom = (emp.getDominio() != null && !emp.getDominio().isBlank())
                            ? emp.getDominio().trim()
                            : "Catálogo comunidad";
                    combined.add(Map.of("nombre", nom, "dominio", dom));
                }
            }
        }

        List<Map<String, String>> externas = clean.length() < 2
                ? listCache.computeIfAbsent("emp:default", k -> cargarEmpresasIniciales())
                : listCache.computeIfAbsent("emp:" + clean.toLowerCase(Locale.ROOT), k -> consultarClearbitEmpresas(clean));

        for (Map<String, String> item : externas) {
            String nom = item.get("nombre");
            if (nom != null && !nom.isBlank() && seen.add(nom.toLowerCase(Locale.ROOT))) {
                combined.add(item);
            }
        }
        return combined;
    }

    @Transactional
    public Map<String, String> registrarEmpresaPersonalizada(String nombre, String dominio) {
        String clean = XssSanitizer.validarSinXss(nombre != null ? nombre : "", "empresa").trim();
        if (clean.length() < 2 || clean.length() > 100) {
            throw new ValidacionNegocioException("El nombre de la empresa debe tener entre 2 y 100 caracteres.");
        }
        String cleanDom = "";
        if (dominio != null && !dominio.isBlank()) {
            cleanDom = XssSanitizer.validarSinXss(dominio, "dominio").trim();
            if (cleanDom.length() > 120) {
                cleanDom = cleanDom.substring(0, 120);
            }
        }
        String norm = sinAcentos(clean);
        if (norm.length() > 100) {
            norm = norm.substring(0, 100);
        }

        if (catalogoEmpresaRepository != null) {
            var existente = catalogoEmpresaRepository.findByNombreNormalizado(norm);
            if (existente.isPresent()) {
                CatalogoEmpresa emp = existente.get();
                return Map.of(
                        "nombre", emp.getNombre(),
                        "dominio", emp.getDominio() != null ? emp.getDominio() : "Catálogo comunidad",
                        "origen", emp.getOrigen() != null ? emp.getOrigen() : "USUARIO"
                );
            }
            CatalogoEmpresa nueva = CatalogoEmpresa.builder()
                    .nombre(clean)
                    .nombreNormalizado(norm)
                    .dominio(cleanDom.isBlank() ? null : cleanDom)
                    .origen("USUARIO")
                    .build();
            CatalogoEmpresa saved = catalogoEmpresaRepository.save(nueva);
            return Map.of(
                    "nombre", saved.getNombre(),
                    "dominio", saved.getDominio() != null ? saved.getDominio() : "Catálogo comunidad",
                    "origen", saved.getOrigen()
            );
        }

        return Map.of(
                "nombre", clean,
                "dominio", cleanDom.isBlank() ? "Catálogo comunidad" : cleanDom,
                "origen", "USUARIO"
        );
    }

    private List<Map<String, String>> cargarEstadosInegi() {
        try {
            String raw = restTemplate.getForObject(INEGI_ESTADOS_URL, String.class);
            JsonNode datos = objectMapper.readTree(raw).path("datos");
            List<Map<String, String>> out = new ArrayList<>();
            for (JsonNode n : datos) {
                String clave = n.path("cve_agee").asText("").trim();
                String nombre = n.path("nom_agee").asText("").trim();
                if (!clave.isBlank() && !nombre.isBlank()) {
                    out.add(Map.of("clave", clave, "nombre", nombre));
                }
            }
            return out;
        } catch (Exception e) {
            log.warn("No fue posible consultar estados en INEGI: {}", e.getMessage());
            return List.of();
        }
    }

    private List<Map<String, String>> cargarMunicipiosInegi(String cveEstado) {
        try {
            String raw = restTemplate.getForObject(INEGI_MUNICIPIOS_URL, String.class, cveEstado);
            JsonNode datos = objectMapper.readTree(raw).path("datos");
            List<Map<String, String>> out = new ArrayList<>();
            for (JsonNode n : datos) {
                String clave = n.path("cve_agem").asText("").trim();
                String nombre = n.path("nom_agem").asText("").trim();
                if (!clave.isBlank() && !nombre.isBlank()) {
                    out.add(Map.of("clave", clave, "nombre", nombre));
                }
            }
            return out;
        } catch (Exception e) {
            log.warn("No fue posible consultar municipios INEGI para {}: {}", cveEstado, e.getMessage());
            return List.of();
        }
    }

    private List<Map<String, String>> cargarColoniasInegi(String cveEstado, String cveMunicipio) {
        try {
            String raw = restTemplate.getForObject(INEGI_COLONIAS_URL, String.class, cveEstado, cveMunicipio);
            JsonNode datos = objectMapper.readTree(raw).path("datos");
            Set<String> seen = new LinkedHashSet<>();
            List<Map<String, String>> out = new ArrayList<>();
            for (JsonNode n : datos) {
                String nombre = formatearTitulo(n.path("nom_asen").asText("").trim());
                String tipo = formatearTitulo(n.path("tipo_asen").asText("Colonia").trim());
                if (!nombre.isBlank() && seen.add(nombre.toLowerCase(Locale.ROOT))) {
                    out.add(Map.of("nombre", nombre, "tipo", tipo));
                }
            }
            return out;
        } catch (Exception e) {
            log.warn("No fue posible consultar asentamientos INEGI {}/{}: {}", cveEstado, cveMunicipio, e.getMessage());
            return List.of();
        }
    }

    private Map<String, Object> consultarZippopotamConInegi(String cp) {
        String rawState = "";
        String rawMunicipio = "";
        Set<String> colonias = new LinkedHashSet<>();

        // 1. Fuente primaria México (SEPOMEX): incluye estado, municipio/alcaldía y asentamientos reales
        try {
            String rawSepomex = restTemplate.getForObject(SEPOMEX_CP_URL, String.class, cp);
            if (rawSepomex != null && !rawSepomex.isBlank()) {
                JsonNode lista = objectMapper.readTree(rawSepomex).path("respuesta").path("codigos_postales");
                if (lista.isArray() && !lista.isEmpty()) {
                    rawState = lista.get(0).path("estado").asText("").trim();
                    rawMunicipio = lista.get(0).path("municipio").asText("").trim();
                    for (JsonNode n : lista) {
                        String asen = n.path("asentamiento").asText("").trim();
                        if (!asen.isBlank()) {
                            colonias.add(asen);
                        }
                    }
                }
            }
        } catch (Exception e) {
            log.debug("SEPOMEX no disponible para CP {}: {}", cp, e.getMessage());
        }

        // 2. Respaldo Zippopotam MX si falta estado o colonias
        if (rawState.isBlank() || colonias.isEmpty()) {
            try {
                String raw = restTemplate.getForObject(ZIPPOPOTAM_MX_URL, String.class, cp);
                if (raw != null && !raw.isBlank()) {
                    JsonNode root = objectMapper.readTree(raw);
                    JsonNode places = root.path("places");
                    if (places.isArray() && !places.isEmpty()) {
                        if (rawState.isBlank()) {
                            rawState = places.get(0).path("state").asText("").trim();
                        }
                        for (JsonNode p : places) {
                            String col = p.path("place name").asText("").trim();
                            if (!col.isBlank()) {
                                colonias.add(col);
                            }
                        }
                    }
                }
            } catch (Exception e) {
                log.warn("Error al consultar CP {} en Zippopotam: {}", cp, e.getMessage());
            }
        }

        // 3. Respaldo Nominatim (OpenStreetMap) si aún falta municipio/alcaldía
        if (rawMunicipio.isBlank() && !rawState.isBlank()) {
            rawMunicipio = consultarMunicipioNominatim(cp);
        }

        if (rawState.isBlank() && colonias.isEmpty()) {
            return Map.of("encontrado", false, "codigoPostal", cp, "mensaje", "Código postal no localizado en catálogo.");
        }

        String estadoNormalizado = normalizarEstadoMexico(rawState);
        String cveEstado = buscarClaveEstadoInegi(estadoNormalizado);
        List<Map<String, String>> municipios = !cveEstado.isBlank()
                ? obtenerMunicipios(cveEstado)
                : List.of();

        Map<String, String> municipioInegi = !rawMunicipio.isBlank() && !municipios.isEmpty()
                ? buscarMunicipioInegi(rawMunicipio, municipios)
                : null;
        String cveMunicipio = municipioInegi != null ? municipioInegi.getOrDefault("clave", "") : "";
        String municipioFinal = municipioInegi != null
                ? municipioInegi.getOrDefault("nombre", rawMunicipio)
                : rawMunicipio;

        if (!cveEstado.isBlank() && !cveMunicipio.isBlank()) {
            for (Map<String, String> colItem : obtenerColonias(cveEstado, cveMunicipio)) {
                String nomCol = colItem.get("nombre");
                if (nomCol != null && !nomCol.isBlank()) {
                    colonias.add(nomCol);
                }
            }
        }

        Map<String, Object> res = new LinkedHashMap<>();
        res.put("encontrado", true);
        res.put("codigoPostal", cp);
        res.put("estado", estadoNormalizado);
        res.put("cveEstado", cveEstado);
        res.put("municipio", municipioFinal);
        res.put("cveMunicipio", cveMunicipio);
        res.put("colonias", new ArrayList<>(colonias));
        res.put("municipios", municipios);
        return res;
    }

    private String consultarMunicipioNominatim(String cp) {
        try {
            HttpHeaders headers = new HttpHeaders();
            headers.set(HttpHeaders.USER_AGENT, "GestoPagoApp/1.0");
            var response = restTemplate.exchange(
                    NOMINATIM_CP_URL, HttpMethod.GET, new HttpEntity<>(headers), String.class, cp);
            String body = response != null ? response.getBody() : null;
            if (body == null || body.isBlank()) return "";
            JsonNode arr = objectMapper.readTree(body);
            if (!arr.isArray() || arr.isEmpty()) return "";
            JsonNode addr = arr.get(0).path("address");
            for (String key : List.of("borough", "county", "municipality", "town", "city")) {
                String val = addr.path(key).asText("").trim();
                if (!val.isBlank()) {
                    return val;
                }
            }
        } catch (Exception e) {
            log.debug("Nominatim no disponible para CP {}: {}", cp, e.getMessage());
        }
        return "";
    }

    private Map<String, String> buscarMunicipioInegi(String rawMunicipio, List<Map<String, String>> municipios) {
        String target = sinAcentos(rawMunicipio)
                .replaceFirst("^alcaldia\\s+", "")
                .replaceFirst("^delegacion\\s+", "")
                .replaceFirst("^municipio\\s+de\\s+", "")
                .trim();
        if (target.isBlank()) return null;

        for (Map<String, String> m : municipios) {
            if (sinAcentos(m.get("nombre")).equals(target)) {
                return m;
            }
        }
        for (Map<String, String> m : municipios) {
            String cand = sinAcentos(m.get("nombre"));
            if (!cand.isBlank() && (cand.startsWith(target) || target.startsWith(cand) || cand.contains(target))) {
                return m;
            }
        }
        return null;
    }

    private List<Map<String, String>> cargarOcupacionesIniciales() {
        Set<String> seen = new LinkedHashSet<>();
        List<Map<String, String>> aggregated = new ArrayList<>();
        for (String seed : List.of("ingeniero", "contador", "administrador", "medico")) {
            for (Map<String, String> item : consultarEscoOcupaciones(seed, 8)) {
                String nombre = item.get("nombre");
                if (nombre != null && seen.add(nombre.toLowerCase(Locale.ROOT))) {
                    aggregated.add(item);
                }
            }
        }
        return aggregated;
    }

    private List<Map<String, String>> consultarEscoOcupaciones(String query, int limit) {
        try {
            String url = UriComponentsBuilder.fromHttpUrl(ESCO_SEARCH_URL)
                    .queryParam("language", "es")
                    .queryParam("type", "occupation")
                    .queryParam("limit", limit)
                    .queryParam("text", query)
                    .toUriString();
            String raw = restTemplate.getForObject(url, String.class);
            JsonNode results = objectMapper.readTree(raw).path("_embedded").path("results");
            Set<String> seen = new LinkedHashSet<>();
            List<Map<String, String>> out = new ArrayList<>();
            for (JsonNode n : results) {
                String title = n.path("title").asText("").trim();
                if (!title.isBlank() && !XssSanitizer.containsXss(title) && seen.add(title.toLowerCase(Locale.ROOT))) {
                    String formatted = Character.toUpperCase(title.charAt(0)) + title.substring(1);
                    out.add(Map.of("nombre", formatted));
                }
            }
            return out;
        } catch (Exception e) {
            log.warn("No fue posible consultar ocupaciones ESCO ({}): {}", query, e.getMessage());
            return List.of();
        }
    }

    private List<Map<String, String>> cargarEmpresasIniciales() {
        Set<String> seen = new LinkedHashSet<>();
        List<Map<String, String>> aggregated = new ArrayList<>();
        for (String seed : List.of("mexico", "bbva", "bimbo", "telcel", "banorte")) {
            for (Map<String, String> item : consultarClearbitEmpresas(seed)) {
                String nombre = item.get("nombre");
                if (nombre != null && seen.add(nombre.toLowerCase(Locale.ROOT))) {
                    aggregated.add(item);
                }
            }
        }
        return aggregated;
    }

    private List<Map<String, String>> consultarClearbitEmpresas(String query) {
        try {
            String url = CLEARBIT_URL + "?query=" + URLEncoder.encode(query, StandardCharsets.UTF_8);
            String raw = restTemplate.getForObject(url, String.class);
            JsonNode arr = objectMapper.readTree(raw);
            Set<String> seen = new LinkedHashSet<>();
            List<Map<String, String>> out = new ArrayList<>();
            if (arr.isArray()) {
                for (JsonNode n : arr) {
                    String name = n.path("name").asText("").trim();
                    String domain = n.path("domain").asText("").trim();
                    if (!name.isBlank() && !XssSanitizer.containsXss(name) && seen.add(name.toLowerCase(Locale.ROOT))) {
                        out.add(Map.of("nombre", name, "dominio", domain));
                    }
                }
            }
            return out;
        } catch (Exception e) {
            log.warn("No fue posible consultar empresas Clearbit ({}): {}", query, e.getMessage());
            return List.of();
        }
    }

    private String buscarClaveEstadoInegi(String estado) {
        String target = sinAcentos(estado);
        for (Map<String, String> est : obtenerEstados()) {
            if (sinAcentos(est.get("nombre")).equals(target)) {
                return est.get("clave");
            }
        }
        return "";
    }

    private String normalizarEstadoMexico(String raw) {
        String s = sinAcentos(raw);
        if (s.equals("distrito federal") || s.equals("cdmx")) {
            return "Ciudad de México";
        }
        if (s.equals("mexico") || s.equals("estado de mexico")) {
            return "México";
        }
        if (s.equals("coahuila") || s.equals("coahuila de zaragoza")) {
            return "Coahuila de Zaragoza";
        }
        if (s.equals("michoacan") || s.equals("michoacan de ocampo")) {
            return "Michoacán de Ocampo";
        }
        if (s.equals("veracruz") || s.equals("veracruz de ignacio de la llave")) {
            return "Veracruz de Ignacio de la Llave";
        }
        return raw;
    }

    private String sinAcentos(String s) {
        if (s == null) return "";
        String norm = Normalizer.normalize(s, Normalizer.Form.NFD).replaceAll("\\p{M}", "");
        return norm.trim().toLowerCase(Locale.ROOT);
    }

    private String formatearTitulo(String input) {
        if (input == null || input.isBlank()) return "";
        String[] words = input.toLowerCase(Locale.ROOT).split("\\s+");
        StringBuilder sb = new StringBuilder();
        for (String w : words) {
            if (w.isEmpty()) continue;
            if (sb.length() > 0) sb.append(' ');
            sb.append(Character.toUpperCase(w.charAt(0))).append(w.substring(1));
        }
        return sb.toString();
    }

    private String validarClaveNumerica(String raw, int len, String label) {
        String clean = raw != null ? raw.trim() : "";
        if (!clean.matches("\\d{" + len + "}")) {
            throw new IllegalArgumentException("La " + label + " debe tener " + len + " dígitos.");
        }
        return clean;
    }
}
