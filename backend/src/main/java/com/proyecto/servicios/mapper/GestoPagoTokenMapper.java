package com.proyecto.servicios.mapper;

import com.proyecto.servicios.entity.gestopago.GestoPagoToken;
import com.proyecto.servicios.model.gestopago.GestoPagoAuthResponse;

public interface GestoPagoTokenMapper {

    GestoPagoToken toEntity(GestoPagoAuthResponse response);

    void updateEntity(GestoPagoAuthResponse response, GestoPagoToken entity);
}
