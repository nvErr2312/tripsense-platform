CREATE TABLE IF NOT EXISTS itinerary_item_comments (
    id UUID PRIMARY KEY,
    trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    itinerary_item_id UUID NOT NULL REFERENCES itinerary_items(id) ON DELETE CASCADE,
    author_user_id UUID NOT NULL,
    content TEXT NOT NULL,
    edited_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT ck_itinerary_item_comments_content_len
        CHECK (char_length(btrim(content)) BETWEEN 1 AND 1000)
);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_comments_item_created
    ON itinerary_item_comments (itinerary_item_id, created_at ASC, id ASC);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_comments_trip
    ON itinerary_item_comments (trip_id);

CREATE TABLE IF NOT EXISTS itinerary_item_reactions (
    id UUID PRIMARY KEY,
    trip_id UUID NOT NULL REFERENCES trips(id) ON DELETE CASCADE,
    itinerary_item_id UUID NOT NULL REFERENCES itinerary_items(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,
    reaction_type VARCHAR(24) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_itinerary_item_reactions_item_user
        UNIQUE (itinerary_item_id, user_id),
    CONSTRAINT ck_itinerary_item_reactions_type
        CHECK (reaction_type IN ('HEART', 'HAHA', 'WOW', 'LIKE', 'SAD', 'FIRE'))
);

CREATE INDEX IF NOT EXISTS idx_itinerary_item_reactions_trip_item
    ON itinerary_item_reactions (trip_id, itinerary_item_id);
