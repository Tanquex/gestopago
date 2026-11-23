package com.proyecto.servicios.exception;

import lombok.Getter;

import java.time.LocalDateTime;

@Getter
public class SessionAlreadyActiveException extends RuntimeException {

    private final String errorCode = "SESSION_ALREADY_ACTIVE";
    private final String activeDevice;
    private final LocalDateTime activeSince;

    public SessionAlreadyActiveException(String message, String activeDevice, LocalDateTime activeSince) {
        super(message);
        this.activeDevice = activeDevice;
        this.activeSince = activeSince;
    }
}
