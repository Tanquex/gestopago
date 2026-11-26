import { apiClient } from './apiClient';

export interface CatalogoClaveNombre {
  clave: string;
  nombre: string;
}

export interface ColoniaItem {
  nombre: string;
  tipo: string;
}

export interface CodigoPostalLookup {
  encontrado: boolean;
  codigoPostal: string;
  estado?: string;
  cveEstado?: string;
  municipio?: string;
  cveMunicipio?: string;
  colonias?: string[];
  municipios?: CatalogoClaveNombre[];
  mensaje?: string;
}

export interface OcupacionItem {
  nombre: string;
}

export interface EmpresaItem {
  nombre: string;
  dominio?: string;
}

export const registroCatalogApi = {
  async fetchEstados(): Promise<CatalogoClaveNombre[]> {
    const res = await apiClient.get<CatalogoClaveNombre[]>('/api/v1/catalogos-registro/estados');
    return res.data || [];
  },

  async fetchMunicipios(cveEstado: string): Promise<CatalogoClaveNombre[]> {
    if (!cveEstado) return [];
    const res = await apiClient.get<CatalogoClaveNombre[]>(
      `/api/v1/catalogos-registro/municipios/${encodeURIComponent(cveEstado)}`,
    );
    return res.data || [];
  },

  async fetchColonias(cveEstado: string, cveMunicipio: string): Promise<ColoniaItem[]> {
    if (!cveEstado || !cveMunicipio) return [];
    const res = await apiClient.get<ColoniaItem[]>(
      `/api/v1/catalogos-registro/colonias/${encodeURIComponent(cveEstado)}/${encodeURIComponent(cveMunicipio)}`,
    );
    return res.data || [];
  },

  async lookupPostalCode(cp: string): Promise<CodigoPostalLookup> {
    const res = await apiClient.get<CodigoPostalLookup>(
      `/api/v1/catalogos-registro/codigo-postal/${encodeURIComponent(cp)}`,
    );
    return res.data;
  },

  async searchOcupaciones(q: string): Promise<OcupacionItem[]> {
    const res = await apiClient.get<OcupacionItem[]>('/api/v1/catalogos-registro/ocupaciones', {
      params: { q },
    });
    return res.data || [];
  },

  async searchEmpresas(q: string): Promise<EmpresaItem[]> {
    const res = await apiClient.get<EmpresaItem[]>('/api/v1/catalogos-registro/empresas', {
      params: { q },
    });
    return res.data || [];
  },

  async addCustomEmpresa(nombre: string): Promise<EmpresaItem> {
    const res = await apiClient.post<EmpresaItem>('/api/v1/catalogos-registro/empresas', {
      nombre,
    });
    return res.data;
  },
};
