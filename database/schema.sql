-- ============================================================================
-- Your Car Your Way - PostgreSQL schema
-- Architecture Definition Document v1.1
-- Target database: PostgreSQL 18.6 (Amazon RDS Multi-AZ)
--
-- Notes:
-- - Durable business data is stored in PostgreSQL.
-- - Search proposals are calculated dynamically by the backend.
-- - Only the selected/booked proposal is persisted as rental_offers.
-- - rental_offers and reservations are linked 1-to-1 through
--   reservations.rental_offer_id UNIQUE NOT NULL.
-- - Financial values use NUMERIC(12,2), never FLOAT/DOUBLE.
-- - Timestamps use TIMESTAMPTZ and the application works in UTC.
-- ============================================================================

BEGIN;

SET TIME ZONE 'UTC';

-- --------------------------------------------------------------------------
-- Users / authentication
-- --------------------------------------------------------------------------

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           VARCHAR(320) NOT NULL UNIQUE,
    password_hash   VARCHAR(255) NOT NULL,
    status          VARCHAR(20) NOT NULL DEFAULT 'ACTIVE'
                    CHECK (status IN ('ACTIVE', 'DISABLED', 'DELETED')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE user_profiles (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL UNIQUE,
    first_name      VARCHAR(100),
    last_name       VARCHAR(100),
    birth_date      DATE,
    address_line1   VARCHAR(255),
    address_line2   VARCHAR(255),
    postal_code     VARCHAR(30),
    city_name       VARCHAR(150),
    country_code    CHAR(2),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_user_profiles_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT chk_user_profiles_country_code
        CHECK (country_code IS NULL OR country_code = UPPER(country_code))
);

CREATE TABLE password_reset_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL,
    token_hash      VARCHAR(255) NOT NULL UNIQUE,
    expires_at      TIMESTAMPTZ NOT NULL,
    used_at         TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_password_reset_tokens_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT chk_password_reset_expiry
        CHECK (expires_at > created_at),
    CONSTRAINT chk_password_reset_used_at
        CHECK (used_at IS NULL OR used_at >= created_at)
);

-- --------------------------------------------------------------------------
-- Geography / agencies
-- --------------------------------------------------------------------------

CREATE TABLE countries (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    iso_code        CHAR(2) NOT NULL UNIQUE,
    name            VARCHAR(150) NOT NULL,

    CONSTRAINT chk_countries_iso_code
        CHECK (iso_code = UPPER(iso_code))
);

CREATE TABLE cities (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    country_id      UUID NOT NULL,
    name            VARCHAR(150) NOT NULL,

    CONSTRAINT fk_cities_country
        FOREIGN KEY (country_id) REFERENCES countries(id) ON DELETE RESTRICT,
    CONSTRAINT uq_cities_country_name
        UNIQUE (country_id, name)
);

CREATE TABLE agencies (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    city_id         UUID NOT NULL,
    name            VARCHAR(180) NOT NULL,
    address_line1   VARCHAR(255) NOT NULL,
    address_line2   VARCHAR(255),
    postal_code     VARCHAR(30) NOT NULL,
    latitude        NUMERIC(9,6),
    longitude       NUMERIC(9,6),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_agencies_city
        FOREIGN KEY (city_id) REFERENCES cities(id) ON DELETE RESTRICT,
    CONSTRAINT chk_agencies_latitude
        CHECK (latitude IS NULL OR latitude BETWEEN -90 AND 90),
    CONSTRAINT chk_agencies_longitude
        CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180)
);

-- --------------------------------------------------------------------------
-- Vehicles / ACRISS categories
-- --------------------------------------------------------------------------

CREATE TABLE vehicle_categories (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    acriss_code     CHAR(4) NOT NULL UNIQUE,
    name            VARCHAR(150) NOT NULL,

    CONSTRAINT chk_vehicle_categories_acriss_code
        CHECK (char_length(trim(acriss_code)) = 4 AND acriss_code = UPPER(acriss_code))
);

CREATE TABLE vehicles (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    current_agency_id   UUID NOT NULL,
    vehicle_category_id UUID NOT NULL,
    registration_number VARCHAR(50) NOT NULL UNIQUE,
    brand               VARCHAR(100) NOT NULL,
    model               VARCHAR(100) NOT NULL,
    status              VARCHAR(20) NOT NULL DEFAULT 'AVAILABLE'
                        CHECK (status IN ('AVAILABLE', 'RENTED', 'MAINTENANCE')),

    CONSTRAINT fk_vehicles_current_agency
        FOREIGN KEY (current_agency_id) REFERENCES agencies(id) ON DELETE RESTRICT,
    CONSTRAINT fk_vehicles_category
        FOREIGN KEY (vehicle_category_id) REFERENCES vehicle_categories(id) ON DELETE RESTRICT
);

-- --------------------------------------------------------------------------
-- Rental offers / reservations
-- --------------------------------------------------------------------------

CREATE TABLE rental_offers (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    departure_agency_id   UUID NOT NULL,
    return_agency_id      UUID NOT NULL,
    vehicle_id            UUID NOT NULL,
    start_datetime        TIMESTAMPTZ NOT NULL,
    end_datetime          TIMESTAMPTZ NOT NULL,
    total_price           NUMERIC(12,2) NOT NULL,
    currency              CHAR(3) NOT NULL,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_rental_offers_departure_agency
        FOREIGN KEY (departure_agency_id) REFERENCES agencies(id) ON DELETE RESTRICT,
    CONSTRAINT fk_rental_offers_return_agency
        FOREIGN KEY (return_agency_id) REFERENCES agencies(id) ON DELETE RESTRICT,
    CONSTRAINT fk_rental_offers_vehicle
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE RESTRICT,
    CONSTRAINT chk_rental_offers_dates
        CHECK (end_datetime > start_datetime),
    CONSTRAINT chk_rental_offers_total_price
        CHECK (total_price > 0),
    CONSTRAINT chk_rental_offers_currency
        CHECK (currency = UPPER(currency) AND char_length(trim(currency)) = 3)
);

CREATE TABLE reservations (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_number      VARCHAR(50) NOT NULL UNIQUE,
    user_id             UUID NOT NULL,
    rental_offer_id     UUID NOT NULL UNIQUE,
    status              VARCHAR(20) NOT NULL DEFAULT 'CONFIRMED'
                        CHECK (status IN ('CONFIRMED', 'CANCELLED', 'COMPLETED')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_reservations_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT fk_reservations_rental_offer
        FOREIGN KEY (rental_offer_id) REFERENCES rental_offers(id) ON DELETE RESTRICT
);

-- The reverse mandatory side of the 1-to-1 relation (every persisted RentalOffer
-- must have one Reservation) is guaranteed by the application transaction:
-- after a verified Stripe success webhook, RentalOffer + Reservation + Payment
-- are inserted atomically in one PostgreSQL transaction.

-- --------------------------------------------------------------------------
-- Payments / refunds
-- --------------------------------------------------------------------------

CREATE TABLE payments (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    reservation_id      UUID NOT NULL UNIQUE,
    provider            VARCHAR(50) NOT NULL DEFAULT 'STRIPE',
    provider_payment_id VARCHAR(255) NOT NULL UNIQUE,
    amount              NUMERIC(12,2) NOT NULL,
    currency            CHAR(3) NOT NULL,
    status              VARCHAR(30) NOT NULL DEFAULT 'SUCCEEDED'
                        CHECK (status IN ('SUCCEEDED', 'PARTIALLY_REFUNDED', 'REFUNDED')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_payments_reservation
        FOREIGN KEY (reservation_id) REFERENCES reservations(id) ON DELETE RESTRICT,
    CONSTRAINT chk_payments_amount
        CHECK (amount > 0),
    CONSTRAINT chk_payments_currency
        CHECK (currency = UPPER(currency) AND char_length(trim(currency)) = 3)
);

CREATE TABLE refunds (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    payment_id          UUID NOT NULL,
    provider_refund_id  VARCHAR(255) NOT NULL UNIQUE,
    amount              NUMERIC(12,2) NOT NULL,
    currency            CHAR(3) NOT NULL,
    status              VARCHAR(20) NOT NULL DEFAULT 'PENDING'
                        CHECK (status IN ('PENDING', 'SUCCEEDED', 'FAILED')),
    reason              VARCHAR(500),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_refunds_payment
        FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE RESTRICT,
    CONSTRAINT chk_refunds_amount
        CHECK (amount > 0),
    CONSTRAINT chk_refunds_currency
        CHECK (currency = UPPER(currency) AND char_length(trim(currency)) = 3)
);

-- Business rule handled transactionally in the Spring Boot service layer:
-- SUM(refunds.amount for successful refunds) must never exceed payments.amount.
-- Cancellation less than 7 days before rental_offers.start_datetime => refund 25%.

-- --------------------------------------------------------------------------
-- Customer support
-- --------------------------------------------------------------------------

CREATE TABLE support_conversations (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL,
    channel         VARCHAR(20) NOT NULL
                    CHECK (channel IN ('MESSAGE', 'CHAT', 'VIDEO')),
    subject         VARCHAR(255) NOT NULL,
    status          VARCHAR(20) NOT NULL DEFAULT 'OPEN'
                    CHECK (status IN ('OPEN', 'CLOSED')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at       TIMESTAMPTZ,

    CONSTRAINT fk_support_conversations_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE RESTRICT,
    CONSTRAINT chk_support_conversations_closed_at
        CHECK (closed_at IS NULL OR closed_at >= created_at)
);

CREATE TABLE support_messages (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL,
    sender_type     VARCHAR(20) NOT NULL
                    CHECK (sender_type IN ('CUSTOMER', 'SUPPORT')),
    content         TEXT NOT NULL,
    sent_at         TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    read_at         TIMESTAMPTZ,

    CONSTRAINT fk_support_messages_conversation
        FOREIGN KEY (conversation_id) REFERENCES support_conversations(id) ON DELETE CASCADE,
    CONSTRAINT chk_support_messages_read_at
        CHECK (read_at IS NULL OR read_at >= sent_at)
);

CREATE TABLE video_sessions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id     UUID NOT NULL,
    session_reference   VARCHAR(255) NOT NULL UNIQUE,
    status              VARCHAR(20) NOT NULL DEFAULT 'PENDING'
                        CHECK (status IN ('PENDING', 'ACTIVE', 'ENDED')),
    started_at          TIMESTAMPTZ,
    ended_at            TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_video_sessions_conversation
        FOREIGN KEY (conversation_id) REFERENCES support_conversations(id) ON DELETE CASCADE,
    CONSTRAINT chk_video_sessions_dates
        CHECK (ended_at IS NULL OR started_at IS NULL OR ended_at >= started_at)
);

-- --------------------------------------------------------------------------
-- Minimum indexes required by the Architecture Definition Document
-- --------------------------------------------------------------------------

-- users(email) is already covered by UNIQUE.
CREATE INDEX idx_reservations_user_id
    ON reservations(user_id);

-- reservations(booking_number) is already covered by UNIQUE.
-- reservations(rental_offer_id) is already covered by UNIQUE (1-to-1).

CREATE INDEX idx_rental_offers_dates
    ON rental_offers(start_datetime, end_datetime);

CREATE INDEX idx_rental_offers_agencies
    ON rental_offers(departure_agency_id, return_agency_id);

CREATE INDEX idx_vehicles_agency_category
    ON vehicles(current_agency_id, vehicle_category_id);

CREATE INDEX idx_agencies_city_id
    ON agencies(city_id);

-- payments(provider_payment_id) is already covered by UNIQUE.
CREATE INDEX idx_support_conversations_user_id
    ON support_conversations(user_id);

CREATE INDEX idx_support_messages_conversation_sent_at
    ON support_messages(conversation_id, sent_at);

-- Additional foreign-key indexes useful for joins.
CREATE INDEX idx_cities_country_id
    ON cities(country_id);

CREATE INDEX idx_password_reset_tokens_user_id
    ON password_reset_tokens(user_id);

CREATE INDEX idx_rental_offers_vehicle_id
    ON rental_offers(vehicle_id);

CREATE INDEX idx_refunds_payment_id
    ON refunds(payment_id);

CREATE INDEX idx_video_sessions_conversation_id
    ON video_sessions(conversation_id);

-- --------------------------------------------------------------------------
-- Comments documenting business rules enforced in the backend
-- --------------------------------------------------------------------------

COMMENT ON TABLE rental_offers IS
'Snapshot of the selected rental proposal. Search proposals not booked are not persisted.';

COMMENT ON COLUMN reservations.rental_offer_id IS
'UNIQUE and NOT NULL: one persisted RentalOffer corresponds to exactly one Reservation.';

COMMENT ON TABLE payments IS
'Persisted after a verified Stripe payment_intent.succeeded webhook; card data is never stored.';

COMMENT ON TABLE refunds IS
'Total successful refunds for one payment must not exceed the payment amount; enforced transactionally by the backend.';

COMMENT ON TABLE support_messages IS
'Persistent support/chat history. Valkey Pub/Sub is used only for inter-instance real-time distribution.';

COMMIT;
