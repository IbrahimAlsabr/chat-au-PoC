package com.yourcaryourway.chatpoc.model;

import java.time.Instant;

public record OutgoingChatMessage(
        String sender,
        String content,
        Instant sentAt,
        String type
) {
}
