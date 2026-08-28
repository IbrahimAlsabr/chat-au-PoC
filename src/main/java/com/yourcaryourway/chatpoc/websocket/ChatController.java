package com.yourcaryourway.chatpoc.websocket;

import com.yourcaryourway.chatpoc.model.IncomingChatMessage;
import com.yourcaryourway.chatpoc.model.OutgoingChatMessage;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.SendTo;
import org.springframework.stereotype.Controller;

import java.time.Instant;

@Controller
public class ChatController {

    @MessageMapping("/chat.send")
    @SendTo("/topic/chat")
    public OutgoingChatMessage send(IncomingChatMessage incoming) {
        String sender = normalize(incoming.sender());
        String content = normalize(incoming.content());

        if (sender.isBlank() || sender.length() > 40) {
            throw new IllegalArgumentException("Le pseudo est obligatoire et limité à 40 caractères.");
        }

        if (content.isBlank() || content.length() > 1_000) {
            throw new IllegalArgumentException("Le message est obligatoire et limité à 1000 caractères.");
        }

        return new OutgoingChatMessage(
                sender,
                content,
                Instant.now(),
                "CHAT"
        );
    }

    private String normalize(String value) {
        return value == null ? "" : value.trim();
    }
}
