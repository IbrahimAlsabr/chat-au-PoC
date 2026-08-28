-- ============================================================================
-- Your Car Your Way
-- PostgreSQL schema
-- Architecture baseline: PostgreSQL 18.6
--
-- Scope:
--   Users / profiles / password reset
--   Countries / cities / agencies
--   ACRISS vehicle categories
--   Reservations
--   Payments / refunds
--   Customer support messages / chat / video sessions
--
-- Important business rule:
--   A reservation is created by the backend only after the payment provider
--   confirms a successful payment. The Reservation + Payment inserts are
--   committed in the same database transaction.
-- ============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- USERS
-- ============================================================================

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           VARCHAR(255) NOT NULL,
    password_hash   VARCHAR(255) NOT NULL,
    status          VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT ck_users_status
        CHECK (status IN ('ACTIVE', 'DISABLED', 'DELETED'))
);

-- E-mail uniqueness is case-insensitive.
CREATE UNIQUE INDEX ux_users_email_lower
    ON users (LOWER(email));


CREATE TABLE user_profiles (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL UNIQUE,
    first_name      VARCHAR(100) NOT NULL,
    last_name       VARCHAR(100) NOT NULL,
    birth_date      DATE,
    address_line1   VARCHAR(255),
    address_line2   VARCHAR(255),
    postal_code     VARCHAR(20),
    city_name       VARCHAR(150),
    country_code    CHAR(2),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_user_profiles_user
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT ck_user_profiles_country_code
        CHECK (
            country_code IS NULL
            OR country_code ~ '^[A-Z]{2}$'
        )
);


CREATE TABLE password_reset_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL,
    token_hash      VARCHAR(255) NOT NULL UNIQUE,
    expires_at      TIMESTAMPTZ NOT NULL,
    used_at         TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_password_reset_tokens_user
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT ck_password_reset_tokens_expiration
        CHECK (expires_at > created_at),

    CONSTRAINT ck_password_reset_tokens_used_at
        CHECK (used_at IS NULL OR used_at >= created_at)
);

CREATE INDEX ix_password_reset_tokens_user
    ON password_reset_tokens (user_id);

CREATE INDEX ix_password_reset_tokens_expires_at
    ON password_reset_tokens (expires_at);


-- ============================================================================
-- GEOGRAPHY / AGENCIES
-- ============================================================================

CREATE TABLE countries (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    iso_code        CHAR(2) NOT NULL UNIQUE,
    name            VARCHAR(100) NOT NULL,

    CONSTRAINT ck_countries_iso_code
        CHECK (iso_code ~ '^[A-Z]{2}$')
);


CREATE TABLE cities (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    country_id      UUID NOT NULL,
    name            VARCHAR(150) NOT NULL,

    CONSTRAINT fk_cities_country
        FOREIGN KEY (country_id)
        REFERENCES countries(id)
        ON DELETE RESTRICT
);

CREATE UNIQUE INDEX ux_cities_country_name
    ON cities (country_id, LOWER(name));

CREATE INDEX ix_cities_country
    ON cities (country_id);


CREATE TABLE agencies (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    city_id         UUID NOT NULL,
    name            VARCHAR(200) NOT NULL,
    address_line1   VARCHAR(255) NOT NULL,
    address_line2   VARCHAR(255),
    postal_code     VARCHAR(20),
    latitude        NUMERIC(9,6),
    longitude       NUMERIC(9,6),
    status          VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_agencies_city
        FOREIGN KEY (city_id)
        REFERENCES cities(id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_agencies_status
        CHECK (status IN ('ACTIVE', 'INACTIVE')),

    CONSTRAINT ck_agencies_latitude
        CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),

    CONSTRAINT ck_agencies_longitude
        CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)
);

CREATE INDEX ix_agencies_city
    ON agencies (city_id);

CREATE INDEX ix_agencies_status
    ON agencies (status);


-- ============================================================================
-- VEHICLE CATEGORIES
-- ============================================================================

CREATE TABLE vehicle_categories (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    acriss_code     VARCHAR(4) NOT NULL UNIQUE,
    name            VARCHAR(100) NOT NULL,
    description     TEXT,
    active          BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT ck_vehicle_categories_acriss
        CHECK (acriss_code ~ '^[A-Z]{4}$')
);


-- ============================================================================
-- RESERVATIONS
-- ============================================================================

CREATE TABLE reservations (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_number          VARCHAR(30) NOT NULL UNIQUE,
    user_id                 UUID NOT NULL,
    pickup_agency_id        UUID NOT NULL,
    return_agency_id        UUID NOT NULL,
    vehicle_category_id     UUID NOT NULL,

    start_datetime          TIMESTAMPTZ NOT NULL,
    end_datetime            TIMESTAMPTZ NOT NULL,

    total_amount            NUMERIC(12,2) NOT NULL,
    currency                CHAR(3) NOT NULL,
    status                  VARCHAR(20) NOT NULL DEFAULT 'CONFIRMED',

    created_at              TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cancelled_at            TIMESTAMPTZ,

    CONSTRAINT fk_reservations_user
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_reservations_pickup_agency
        FOREIGN KEY (pickup_agency_id)
        REFERENCES agencies(id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_reservations_return_agency
        FOREIGN KEY (return_agency_id)
        REFERENCES agencies(id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_reservations_vehicle_category
        FOREIGN KEY (vehicle_category_id)
        REFERENCES vehicle_categories(id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_reservations_dates
        CHECK (end_datetime > start_datetime),

    CONSTRAINT ck_reservations_amount
        CHECK (total_amount > 0),

    CONSTRAINT ck_reservations_currency
        CHECK (currency ~ '^[A-Z]{3}$'),

    CONSTRAINT ck_reservations_status
        CHECK (status IN ('CONFIRMED', 'CANCELLED', 'COMPLETED')),

    CONSTRAINT ck_reservations_cancelled_at
        CHECK (
            (status = 'CANCELLED' AND cancelled_at IS NOT NULL)
            OR
            (status <> 'CANCELLED' AND cancelled_at IS NULL)
        )
);

CREATE INDEX ix_reservations_user_start
    ON reservations (user_id, start_datetime);

CREATE INDEX ix_reservations_pickup_agency
    ON reservations (pickup_agency_id);

CREATE INDEX ix_reservations_return_agency
    ON reservations (return_agency_id);

CREATE INDEX ix_reservations_vehicle_category
    ON reservations (vehicle_category_id);

CREATE INDEX ix_reservations_status
    ON reservations (status);

CREATE INDEX ix_reservations_start_datetime
    ON reservations (start_datetime);


-- ============================================================================
-- PAYMENTS / REFUNDS
-- ============================================================================

CREATE TABLE payments (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    reservation_id          UUID NOT NULL UNIQUE,
    provider                VARCHAR(50) NOT NULL DEFAULT 'STRIPE',
    provider_payment_id     VARCHAR(255) NOT NULL UNIQUE,
    amount                  NUMERIC(12,2) NOT NULL,
    currency                CHAR(3) NOT NULL,
    status                  VARCHAR(30) NOT NULL DEFAULT 'SUCCEEDED',
    created_at              TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_payments_reservation
        FOREIGN KEY (reservation_id)
        REFERENCES reservations(id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_payments_amount
        CHECK (amount > 0),

    CONSTRAINT ck_payments_currency
        CHECK (currency ~ '^[A-Z]{3}$'),

    CONSTRAINT ck_payments_status
        CHECK (
            status IN (
                'SUCCEEDED',
                'PARTIALLY_REFUNDED',
                'REFUNDED'
            )
        )
);

-- reservation_id and provider_payment_id are UNIQUE and therefore already indexed.


CREATE TABLE refunds (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    payment_id              UUID NOT NULL,
    provider_refund_id      VARCHAR(255) UNIQUE,
    amount                  NUMERIC(12,2) NOT NULL,
    currency                CHAR(3) NOT NULL,
    status                  VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    reason                  VARCHAR(255),
    created_at              TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_refunds_payment
        FOREIGN KEY (payment_id)
        REFERENCES payments(id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_refunds_amount
        CHECK (amount > 0),

    CONSTRAINT ck_refunds_currency
        CHECK (currency ~ '^[A-Z]{3}$'),

    CONSTRAINT ck_refunds_status
        CHECK (status IN ('PENDING', 'SUCCEEDED', 'FAILED'))
);

CREATE INDEX ix_refunds_payment
    ON refunds (payment_id);

CREATE INDEX ix_refunds_status
    ON refunds (status);


-- ============================================================================
-- CUSTOMER SUPPORT
-- ============================================================================

CREATE TABLE support_conversations (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL,
    channel         VARCHAR(20) NOT NULL,
    subject         VARCHAR(255),
    status          VARCHAR(20) NOT NULL DEFAULT 'OPEN',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at       TIMESTAMPTZ,

    CONSTRAINT fk_support_conversations_user
        FOREIGN KEY (user_id)
        REFERENCES users(id)
        ON DELETE RESTRICT,

    CONSTRAINT ck_support_conversations_channel
        CHECK (channel IN ('MESSAGE', 'CHAT', 'VIDEO')),

    CONSTRAINT ck_support_conversations_status
        CHECK (status IN ('OPEN', 'CLOSED')),

    CONSTRAINT ck_support_conversations_closed_at
        CHECK (
            (status = 'CLOSED' AND closed_at IS NOT NULL)
            OR
            (status = 'OPEN' AND closed_at IS NULL)
        )
);

CREATE INDEX ix_support_conversations_user
    ON support_conversations (user_id);

CREATE INDEX ix_support_conversations_user_status
    ON support_conversations (user_id, status);


CREATE TABLE support_messages (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id     UUID NOT NULL,
    sender_type         VARCHAR(20) NOT NULL,
    content             TEXT NOT NULL,
    sent_at             TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    read_at             TIMESTAMPTZ,

    CONSTRAINT fk_support_messages_conversation
        FOREIGN KEY (conversation_id)
        REFERENCES support_conversations(id)
        ON DELETE CASCADE,

    CONSTRAINT ck_support_messages_sender_type
        CHECK (sender_type IN ('CUSTOMER', 'SUPPORT_AGENT')),

    CONSTRAINT ck_support_messages_content
        CHECK (char_length(trim(content)) > 0),

    CONSTRAINT ck_support_messages_read_at
        CHECK (read_at IS NULL OR read_at >= sent_at)
);

CREATE INDEX ix_support_messages_conversation_sent
    ON support_messages (conversation_id, sent_at);


CREATE TABLE video_sessions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id     UUID NOT NULL,
    session_reference   VARCHAR(255) NOT NULL UNIQUE,
    status              VARCHAR(20) NOT NULL DEFAULT 'CREATED',
    started_at          TIMESTAMPTZ,
    ended_at            TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_video_sessions_conversation
        FOREIGN KEY (conversation_id)
        REFERENCES support_conversations(id)
        ON DELETE CASCADE,

    CONSTRAINT ck_video_sessions_status
        CHECK (status IN ('CREATED', 'ACTIVE', 'ENDED', 'FAILED')),

    CONSTRAINT ck_video_sessions_dates
        CHECK (
            ended_at IS NULL
            OR (
                started_at IS NOT NULL
                AND ended_at >= started_at
            )
        )
);

CREATE INDEX ix_video_sessions_conversation
    ON video_sessions (conversation_id);


-- ============================================================================
-- DATABASE-LEVEL COMMENTS FOR BUSINESS RULES ENFORCED BY THE BACKEND
-- ============================================================================

COMMENT ON TABLE reservations IS
'Created only after successful payment confirmation from Stripe. '
'The backend creates Reservation and Payment in the same local DB transaction.';

COMMENT ON COLUMN reservations.start_datetime IS
'Reservation modification is allowed only until 48 hours before this timestamp. '
'This rule is enforced by the backend service.';

COMMENT ON TABLE refunds IS
'Refund amount is calculated by the backend. '
'If cancellation occurs less than 7 days before reservation start, the refund is 25%. '
'The backend also ensures the total successful refunds never exceed the successful payment amount.';

COMMENT ON TABLE payments IS
'No card number, CVV or card expiration date is stored. '
'Only the external payment provider reference is persisted.';

COMMENT ON TABLE support_messages IS
'Used for asynchronous messages and real-time chat history. '
'Real-time transport is handled by secure WebSocket/WSS.';

COMMENT ON TABLE video_sessions IS
'Stores video-session metadata only. Audio/video content is not persisted.';


COMMIT;
