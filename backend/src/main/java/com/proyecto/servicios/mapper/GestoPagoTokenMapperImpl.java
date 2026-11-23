package com.proyecto.servicios.mapper;

import com.proyecto.servicios.entity.gestopago.GestoPagoToken;
import com.proyecto.servicios.model.gestopago.GestoPagoAuthResponse;
import org.springframework.stereotype.Component;

@Component
public class GestoPagoTokenMapperImpl implements GestoPagoTokenMapper {

    @Override
    public GestoPagoToken toEntity(GestoPagoAuthResponse response) {
        if (response == null) {
            return null;
        }
        GestoPagoToken token = new GestoPagoToken();
        token.setToken(response.getToken());
        token.setTokenType(response.getTokenType());
        token.setExpiresIn(response.getExpiresIn());
        return token;
    }

    @Override
    public void updateEntity(GestoPagoAuthResponse response, GestoPagoToken entity) {
        if (response == null || entity == null) {
            return;
        }
        if (response.getToken() != null) {
            entity.setToken(response.getToken());
        }
        if (response.getTokenType() != null) {
            entity.setTokenType(response.getTokenType());
        }
        if (response.getExpiresIn() != null) {
            entity.setExpiresIn(response.getExpiresIn());
        }
    }
}
