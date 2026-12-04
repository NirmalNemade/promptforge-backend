package com.codingshuttle.distributed_lovable.intelligence_service.dto.chat;

public record StreamResponse(String text, String error) {
    public StreamResponse(String text) {
        this(text, null);
    }
}
