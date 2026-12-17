CREATE TABLE trip_notification_outbox (
    id           UUID         PRIMARY KEY,
    dedupe_key   VARCHAR(255) NOT NULL UNIQUE,
    payload      JSONB        NOT NULL,
    attempts     INTEGER      NOT NULL DEFAULT 0,
    next_attempt TIMESTAMPTZ  NOT NULL DEFAULT now(),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE INDEX idx_trip_notification_outbox_due ON trip_notification_outbox (next_attempt);
