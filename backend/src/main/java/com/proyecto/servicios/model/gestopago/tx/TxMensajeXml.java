package com.proyecto.servicios.model.gestopago.tx;

import jakarta.xml.bind.annotation.XmlAccessType;
import jakarta.xml.bind.annotation.XmlAccessorType;
import jakarta.xml.bind.annotation.XmlElement;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

@Data
@NoArgsConstructor
@AllArgsConstructor
@XmlAccessorType(XmlAccessType.FIELD)
public class TxMensajeXml {

    @XmlElement(name = "CODIGO")
    private String codigo;

    @XmlElement(name = "TEXTO")
    private String texto;

    @XmlElement(name = "REFERENCIA")
    private String referencia;

    @XmlElement(name = "PIN")
    private String pin;

    @XmlElement(name = "legend")
    private String legend;

    @XmlElement(name = "ID_TX")
    private String idTx;

    @XmlElement(name = "SALDO")
    private String saldo;

    @XmlElement(name = "UPC")
    private String upc;

    @XmlElement(name = "AUTORIZACION")
    private String autorizacion;
}
