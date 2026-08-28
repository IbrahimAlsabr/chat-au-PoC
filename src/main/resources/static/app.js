const senderInput = document.getElementById("sender");
const connectButton = document.getElementById("connectButton");
const statusBadge = document.getElementById("status");
const messages = document.getElementById("messages");
const form = document.getElementById("messageForm");
const messageInput = document.getElementById("messageInput");
const sendButton = document.getElementById("sendButton");

let stompClient = null;
let connected = false;

function websocketUrl() {
    const scheme = window.location.protocol === "https:" ? "wss" : "ws";
    return `${scheme}://${window.location.host}/ws`;
}

function setConnected(value) {
    connected = value;
    senderInput.disabled = value;
    messageInput.disabled = !value;
    sendButton.disabled = !value;

    statusBadge.textContent = value ? "Connecté" : "Déconnecté";
    statusBadge.className = value
        ? "status status-online"
        : "status status-offline";

    connectButton.textContent = value ? "Se déconnecter" : "Se connecter";

    if (value) {
        messageInput.focus();
    }
}

function clearEmptyState() {
    const emptyState = messages.querySelector(".empty-state");
    if (emptyState) {
        emptyState.remove();
    }
}

function addMessage(message) {
    clearEmptyState();

    const wrapper = document.createElement("article");
    wrapper.className = message.type === "ERROR"
        ? "message message-error"
        : "message";

    const header = document.createElement("div");
    header.className = "message-meta";

    const sender = document.createElement("strong");
    sender.textContent = message.sender;

    const time = document.createElement("time");
    const date = new Date(message.sentAt);
    time.dateTime = message.sentAt;
    time.textContent = date.toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit",
        second: "2-digit"
    });

    const content = document.createElement("p");
    content.textContent = message.content;

    header.append(sender, time);
    wrapper.append(header, content);
    messages.appendChild(wrapper);
    messages.scrollTop = messages.scrollHeight;
}

function addSystemMessage(content, type = "SYSTEM") {
    addMessage({
        sender: "Système",
        content,
        sentAt: new Date().toISOString(),
        type
    });
}

function connect() {
    const sender = senderInput.value.trim();

    if (!sender) {
        senderInput.focus();
        return;
    }

    stompClient = new StompJs.Client({
        brokerURL: websocketUrl(),
        reconnectDelay: 0,
        debug: () => {},
        onConnect: () => {
            stompClient.subscribe("/topic/chat", frame => {
                addMessage(JSON.parse(frame.body));
            });

            setConnected(true);
            addSystemMessage("Connexion au chat établie.");
        },
        onWebSocketClose: () => {
            stompClient = null;
            setConnected(false);
        },
        onStompError: () => {
            addSystemMessage("Erreur STOMP côté serveur.", "ERROR");
        },
        onWebSocketError: () => {
            addSystemMessage("Erreur de connexion WebSocket.", "ERROR");
        }
    });

    stompClient.activate();
}

async function disconnect() {
    if (stompClient) {
        await stompClient.deactivate();
        stompClient = null;
    }
    setConnected(false);
}

connectButton.addEventListener("click", () => {
    if (connected) {
        disconnect();
    } else {
        connect();
    }
});

form.addEventListener("submit", event => {
    event.preventDefault();

    const content = messageInput.value.trim();

    if (!connected || !stompClient || !content) {
        return;
    }

    stompClient.publish({
        destination: "/app/chat.send",
        body: JSON.stringify({
            sender: senderInput.value.trim(),
            content
        })
    });

    messageInput.value = "";
    messageInput.focus();
});

setConnected(false);
