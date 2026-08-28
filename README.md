# Your Car Your Way — PoC Chat

Preuve de concept volontairement **très simple**, limitée à la validation du chat en ligne demandé dans le projet.

## Objectif

Démontrer qu'un client et un conseiller peuvent échanger des messages en temps réel avec la technologie retenue dans l'Architecture Definition Document : **Spring Boot + WebSocket + STOMP**.

## Technologies du PoC

- Java 25 LTS
- Spring Boot 4.1.1
- Maven 3.9.16
- WebSocket + STOMP
- STOMP.js 7.3.0 côté navigateur

## Périmètre

Inclus :
- backend Spring Boot ;
- endpoint WebSocket STOMP ;
- diffusion des messages aux clients connectés ;
- client HTML/CSS/JavaScript minimal servi par Spring Boot ;
- validation simple du pseudo et du message ;
- horodatage du message côté serveur.

Volontairement hors périmètre du PoC :
- authentification ;
- persistance de l'historique du chat ;
- Valkey / diffusion entre plusieurs instances backend ;
- conversations privées ;
- pièces jointes ;
- administration ;
- visioconférence.

Ces éléments restent définis dans l'Architecture Definition Document pour l'application cible. Ils ne sont pas nécessaires pour démontrer la faisabilité technique du **chat temps réel**, qui est l'objectif de ce PoC.

## Prérequis

Utiliser exactement :

```text
Java 25 LTS
Maven 3.9.16
```

## Lancer le PoC

À la racine du projet :

```bash
mvn spring-boot:run
```

Puis ouvrir :

```text
http://localhost:8080
```

Pour la démonstration, ouvrir cette adresse dans **deux onglets ou deux navigateurs**, utiliser deux pseudos différents, se connecter puis envoyer des messages.

## Flux STOMP

Connexion WebSocket :

```text
ws://localhost:8080/ws
```

En HTTPS :

```text
wss://<host>/ws
```

Destination d'envoi :

```text
/app/chat.send
```

Abonnement aux messages :

```text
/topic/chat
```

Message envoyé :

```json
{
  "sender": "Alice",
  "content": "Bonjour !"
}
```

Message diffusé :

```json
{
  "sender": "Alice",
  "content": "Bonjour !",
  "sentAt": "2026-08-29T00:00:00Z",
  "type": "CHAT"
}
```

## Architecture du PoC

```text
Navigateur A                         Navigateur B
     |                                    |
     | WebSocket + STOMP                  | WebSocket + STOMP
     +----------------+  +----------------+
                      |  |
                      v  v
                 Spring Boot 4.1.1
                         |
                  WebSocketConfig
                         |
                   ChatController
                         |
                  /topic/chat
```

Le broker mémoire Spring est volontairement suffisant pour ce PoC à une seule instance.
Dans l'architecture cible, le chat est prévu pour fonctionner sur plusieurs instances avec le mécanisme de diffusion défini dans l'Architecture Definition Document.

## Base de données du projet

Le fichier complet demandé pour créer la structure relationnelle de l'application est fourni séparément dans :

```text
database/schema.sql
```

Le PoC ne démarre pas PostgreSQL et ne dépend pas de ce script : le repository regroupe simplement les deux livrables techniques demandés (PoC chat + structure SQL complète).
