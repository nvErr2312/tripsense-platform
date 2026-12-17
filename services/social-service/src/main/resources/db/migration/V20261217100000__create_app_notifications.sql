CREATE TABLE app_notifications (
    id           UUID         PRIMARY KEY,
    recipient_id UUID         NOT NULL,
    actor_id     UUID,
    actor_ids    UUID[]       NOT NULL DEFAULT '{}',
    type         VARCHAR(64)  NOT NULL,
    category     VARCHAR(32)  NOT NULL,
    target_kind  VARCHAR(32)  NOT NULL,
    target_id    UUID,
    params       JSONB        NOT NULL DEFAULT '{}',
    dedupe_key   VARCHAR(255) NOT NULL,
    read_at      TIMESTAMPTZ,
    pushed_at    TIMESTAMPTZ,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT uq_app_notifications_dedupe UNIQUE (recipient_id, dedupe_key)
);

CREATE INDEX idx_app_notifications_feed
    ON app_notifications (recipient_id, created_at DESC, id DESC);
CREATE INDEX idx_app_notifications_unread
    ON app_notifications (recipient_id) WHERE read_at IS NULL;

CREATE TABLE notification_preferences (
    user_id   UUID    PRIMARY KEY,
    messages  BOOLEAN NOT NULL DEFAULT true,
    community BOOLEAN NOT NULL DEFAULT true,
    trips     BOOLEAN NOT NULL DEFAULT true,
    bookings  BOOLEAN NOT NULL DEFAULT true
);

-- Lets trip invitations, which are addressed by email, reach a signed-in user.
CREATE TABLE notification_user_emails (
    user_id UUID         PRIMARY KEY,
    email   VARCHAR(320) NOT NULL
);
CREATE INDEX idx_notification_user_emails_email ON notification_user_emails (email);

ALTER TABLE chat_fcm_tokens ADD COLUMN IF NOT EXISTS locale VARCHAR(8);
