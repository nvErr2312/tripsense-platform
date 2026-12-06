"use client";

import * as React from "react";
import { Loader2, MapPin, Search, X } from "lucide-react";
import { cn } from "@/lib/utils";
import { useTranslation } from "@/i18n";
import { Input } from "@/components/ui/input";
import type { NearPoint } from "../services/address-service";
import { useAddressSuggestions, useResolveAddress } from "../hooks/use-live-location";
import { MAX_ADDRESS_CHARS, cleanAddressQuery, isSearchable } from "../utils/address";
import type { AddressSuggestion, ResolvedAddress } from "../types";

interface AddressSearchProps {
  /** Results nearer to this point come first (your own position, when you share it). */
  near: NearPoint | null;
  onSelect: (address: ResolvedAddress) => void;
}

/**
 * A box to find the meeting point by house number and street, or by the name of a place. Choosing a
 * result looks up its exact coordinates. It only ever shows plain messages: a failed search never
 * shows what the server said, and tapping the map still works.
 */
export function AddressSearch({ near, onSelect }: AddressSearchProps) {
  const { t } = useTranslation();
  const [text, setText] = React.useState("");
  const [open, setOpen] = React.useState(false);
  const [active, setActive] = React.useState(0);
  const listId = React.useId();

  const { settled, query } = useAddressSuggestions(text, near);
  const resolve = useResolveAddress();

  const searchable = isSearchable(text);
  const results: AddressSuggestion[] = settled ? (query.data ?? []) : [];
  const waiting = searchable && (settled !== cleanAddressQuery(text) || query.isFetching);
  const showPanel = open && text.trim().length > 0;

  const choose = (suggestion: AddressSuggestion) => {
    resolve.mutate(suggestion.placeId, {
      onSuccess: (address) => {
        setText(address.title);
        setOpen(false);
        onSelect(address);
      },
    });
  };

  const onKeyDown = (event: React.KeyboardEvent<HTMLInputElement>) => {
    if (event.key === "Escape") {
      setOpen(false);
      return;
    }
    if (results.length === 0) return;
    if (event.key === "ArrowDown") {
      event.preventDefault();
      setOpen(true);
      setActive((index) => (index + 1) % results.length);
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      setActive((index) => (index - 1 + results.length) % results.length);
    } else if (event.key === "Enter" && open) {
      event.preventDefault();
      choose(results[Math.min(active, results.length - 1)]);
    }
  };

  let message: string | null = null;
  if (resolve.isError) message = t("trip.liveLocation.search.resolveError");
  else if (query.isError && settled) message = t("trip.liveLocation.search.error");
  else if (!searchable) message = t("trip.liveLocation.search.hint");
  else if (waiting) message = t("trip.liveLocation.search.loading");
  else if (results.length === 0 && settled) message = t("trip.liveLocation.search.empty");

  return (
    <div className="relative">
      <label htmlFor={`${listId}-input`} className="mb-1.5 block text-xs font-semibold">
        {t("trip.liveLocation.search.label")}
      </label>
      <div className="relative">
        <Search
          aria-hidden
          className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground"
        />
        <Input
          id={`${listId}-input`}
          role="combobox"
          aria-expanded={showPanel && results.length > 0}
          aria-controls={listId}
          aria-autocomplete="list"
          autoComplete="off"
          value={text}
          maxLength={MAX_ADDRESS_CHARS}
          placeholder={t("trip.liveLocation.search.placeholder")}
          className="pl-9 pr-9"
          onChange={(event) => {
            setText(event.target.value);
            setActive(0);
            setOpen(true);
          }}
          onFocus={() => setOpen(true)}
          onKeyDown={onKeyDown}
        />
        {resolve.isPending ? (
          <Loader2
            aria-hidden
            className="absolute right-3 top-1/2 size-4 -translate-y-1/2 animate-spin text-muted-foreground"
          />
        ) : text ? (
          <button
            type="button"
            aria-label={t("trip.liveLocation.search.clear")}
            onClick={() => {
              setText("");
              setOpen(false);
            }}
            className="absolute right-2 top-1/2 -translate-y-1/2 rounded-full p-1 text-muted-foreground hover:bg-muted"
          >
            <X className="size-4" />
          </button>
        ) : null}
      </div>

      {showPanel && (
        <div className="mt-1.5 overflow-hidden rounded-xl border bg-popover shadow-sm">
          {results.length > 0 && !waiting ? (
            <ul id={listId} role="listbox" className="max-h-64 divide-y overflow-y-auto">
              {results.map((result, index) => (
                <li
                  key={result.placeId}
                  role="option"
                  aria-selected={index === active}
                  onMouseEnter={() => setActive(index)}
                  onMouseDown={(event) => {
                    // Keep the input focused so the list does not close before the click lands.
                    event.preventDefault();
                    choose(result);
                  }}
                  className={cn(
                    "flex cursor-pointer items-start gap-2.5 px-3 py-2",
                    index === active && "bg-primary/5",
                  )}
                >
                  <MapPin aria-hidden className="mt-0.5 size-4 shrink-0 text-primary" />
                  <span className="min-w-0">
                    <span className="block truncate text-sm font-semibold">{result.title}</span>
                    <span className="block text-xs text-muted-foreground">{result.address}</span>
                  </span>
                </li>
              ))}
            </ul>
          ) : (
            message && (
              <p role="status" className="px-3 py-2.5 text-xs text-muted-foreground">
                {message}
              </p>
            )
          )}
        </div>
      )}
    </div>
  );
}
