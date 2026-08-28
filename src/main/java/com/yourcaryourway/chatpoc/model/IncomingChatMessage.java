package com.yourcaryourway.chatpoc.model;

public record IncomingChatMessage(
        String sender,
        String content
) {
}
