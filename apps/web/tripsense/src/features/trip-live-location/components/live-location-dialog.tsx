"use client";

import * as React from "react";
import { toast } from "sonner";
import { Flag, MapPin, Navigation, Radio, Route, Trash2, X } from "lucide-react";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { cn } from "@/lib/utils";
import { useTranslation } from "@/i18n";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import { useAuthStore } from "@/features/auth/store/use-auth-store";
import { useTripCollaboration } from "@/features/trip-management/hooks/use-trip-collaboration";
import { isFeatureDisabledError } from "../services/live-location-service";
import {
  useLiveLocationActions,
  useLiveRoutes,
  useLiveSnapshot,
  useLocationSender,
  useMeetupAnnouncer,
  useMemberHistory,
  useNow,
} from "../hooks/use-live-location";
import { buildRouteLines } from "../utils/route-lines";
import { buildMemberViews, chosenName } from "../utils/view-model";
import type { ResolvedAddress, SharingDuration, TravelMode } from "../types";
import { flagLabelFrom } from "../utils/address";
import { AddressSearch } from "./address-search";
import { GroupMap, type FocusPoint } from "./group-map";
import { MemberList } from "./member-list";

interface LiveLocationDialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  tripId: string;
  tripName: string;
}

const DURATIONS: SharingDuration[] = [15, 30, 60];
const MODES: TravelMode[] = ["walk", "moto", "car"];

export function LiveLocationDialog({
  open,
  onOpenChange,
  tripId,
  tripName,
}: LiveLocationDialogProps) {
  const { t } = useTranslation();
  const user = useAuthStore((state) => state.user);
  const selfId = user?.id ?? null;
  const collaboration = useTripCollaboration(tripId);
  const snapshotQuery = useLiveSnapshot(tripId, open);
  const snapshot = snapshotQuery.data;
  const actions = useLiveLocationActions(tripId);

  const [consentOpen, setConsentOpen] = React.useState(false);
  const [duration, setDuration] = React.useState<SharingDuration>(60);
  const [pickMode, setPickMode] = React.useState(false);
  const [pickedPoint, setPickedPoint] = React.useState<{ lat: number; lng: number } | null>(null);
  const [flagLabel, setFlagLabel] = React.useState("");
  const [labelTouched, setLabelTouched] = React.useState(false);
  const [pickedAddress, setPickedAddress] = React.useState<string | null>(null);
  const [travelMode, setTravelMode] = React.useState<TravelMode>("moto");
  const [selectedUserId, setSelectedUserId] = React.useState<string | null>(null);
  const [focusPoint, setFocusPoint] = React.useState<FocusPoint | null>(null);
  const [showRoutes, setShowRoutes] = React.useState(true);

  const sharing = snapshot?.self.sharing === true;
  const sender = useLocationSender({
    tripId,
    active: open && sharing,
    onSessionLost: () => void snapshotQuery.refetch(),
  });
  const now = useNow();

  const history = useMemberHistory(snapshot);
  const routesQuery = useLiveRoutes(tripId, open && !!snapshot?.meetup);
  // Routes of an older flag are never drawn for a newer one.
  const routes = React.useMemo(
    () =>
      routesQuery.data && routesQuery.data.meetupId === snapshot?.meetup?.id
        ? routesQuery.data.routes
        : [],
    [routesQuery.data, snapshot?.meetup?.id],
  );
  const views = React.useMemo(() => {
    if (!snapshot) return [];
    return buildMemberViews({
      snapshot,
      identities: collaboration.members,
      selfId,
      history,
      fallbackName: t("trip.memberFallback"),
      routes,
    });
  }, [snapshot, collaboration.members, selfId, history, routes, t]);
  const routeLines = React.useMemo(
    () =>
      buildRouteLines({
        routes,
        members: views,
        meetup: snapshot?.meetup ?? null,
        selectedUserId,
        showAll: showRoutes,
      }),
    [routes, views, snapshot?.meetup, selectedUserId, showRoutes],
  );

  const announcer = useMeetupAnnouncer({
    tripId,
    ready: !!snapshot,
    meetup: snapshot?.meetup ?? null,
    selfId,
  });

  const nameOf = React.useCallback(
    (userId: string) =>
      userId === selfId
        ? t("trip.liveLocation.you")
        : views.find((v) => v.userId === userId)?.name ??
          chosenName(collaboration.members.find((m) => m.userId === userId)?.displayName) ??
          t("trip.memberFallback"),
    [views, collaboration.members, selfId, t],
  );

  const recipients = Math.max(0, collaboration.members.length - 1);
  const self = views.find((v) => v.isSelf);
  const minutesLeft = snapshot?.self.sharingUntil
    ? Math.max(0, Math.ceil((Date.parse(snapshot.self.sharingUntil) - now) / 60_000))
    : 0;

  const fail = (error: unknown) => toast.error(getSafeErrorMessage(error));

  const startSharing = () =>
    actions.startSharing.mutate(duration, {
      onSuccess: () => {
        setConsentOpen(false);
        toast.success(t("trip.liveLocation.sharingStarted"));
      },
      onError: fail,
    });

  const stopSharing = () =>
    actions.stopSharing.mutate(undefined, {
      onSuccess: () => toast.success(t("trip.liveLocation.sharingStopped")),
      onError: fail,
    });

  const resetFlagForm = () => {
    setPickMode(false);
    setPickedPoint(null);
    setFlagLabel("");
    setLabelTouched(false);
    setPickedAddress(null);
  };

  // Choosing an address puts the flag exactly there and names it after the address.
  const pickAddress = (address: ResolvedAddress) => {
    setPickedPoint({ lat: address.lat, lng: address.lng });
    setPickedAddress(address.address);
    if (!labelTouched) setFlagLabel(flagLabelFrom(address.title));
    setFocusPoint({ lat: address.lat, lng: address.lng, nonce: Date.now() });
  };

  const sendFlag = () => {
    if (!pickedPoint) return;
    actions.setMeetup.mutate(
      {
        lat: pickedPoint.lat,
        lng: pickedPoint.lng,
        label: flagLabel.trim() || undefined,
        travelMode,
      },
      {
        onSuccess: () => {
          resetFlagForm();
          toast.success(t("trip.liveLocation.flagSent"));
        },
        onError: fail,
      },
    );
  };

  const removeFlag = () =>
    actions.clearMeetup.mutate(undefined, {
      onSuccess: () => toast.success(t("trip.liveLocation.flagRemoved")),
      onError: fail,
    });

  const focusFlag = () => {
    if (snapshot?.meetup) {
      setFocusPoint({ lat: snapshot.meetup.lat, lng: snapshot.meetup.lng, nonce: Date.now() });
    }
    announcer.dismiss();
  };

  const senderMessage =
    sender.status === "denied"
      ? t("trip.liveLocation.permissionDenied")
      : sender.status === "unsupported"
        ? t("trip.liveLocation.unsupported")
        : sender.status === "unavailable"
          ? t("trip.liveLocation.unavailable")
          : null;

  const disabled = isFeatureDisabledError(snapshotQuery.error);
  const meetup = snapshot?.meetup ?? null;

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-w-5xl gap-0 overflow-hidden p-0">
        <DialogHeader className="px-5 pb-3 pt-5">
          <DialogTitle className="flex items-center gap-2">
            <Radio className="size-5 text-primary" />
            {t("trip.liveLocation.title")} · {tripName}
          </DialogTitle>
          <DialogDescription>{t("trip.liveLocation.description")}</DialogDescription>
        </DialogHeader>

        {announcer.announced && (
          <div
            role="status"
            className="mx-5 mb-3 flex items-center gap-3 rounded-xl bg-primary px-4 py-3 text-primary-foreground"
          >
            <Flag className="size-5 shrink-0" />
            <p className="flex-1 text-sm font-semibold">
              {announcer.announced.label
                ? t("trip.liveLocation.flagBannerNamed", {
                    name: nameOf(announcer.announced.setByUserId),
                    place: announcer.announced.label,
                  })
                : t("trip.liveLocation.flagBanner", {
                    name: nameOf(announcer.announced.setByUserId),
                  })}
            </p>
            <Button size="sm" variant="secondary" onClick={focusFlag}>
              {t("trip.liveLocation.viewFlag")}
            </Button>
            <button
              type="button"
              aria-label={t("trip.liveLocation.dismiss")}
              onClick={announcer.dismiss}
              className="rounded-full p-1 hover:bg-white/20"
            >
              <X className="size-4" />
            </button>
          </div>
        )}

        {sharing && (
          <div className="mx-5 mb-3 flex items-center justify-between gap-3 rounded-xl bg-emerald-50 px-4 py-2.5 text-emerald-800">
            <p className="flex items-center gap-2 text-sm font-semibold">
              <span className="relative flex size-2.5">
                <span className="absolute inline-flex size-full animate-ping rounded-full bg-emerald-500 opacity-75" />
                <span className="relative inline-flex size-2.5 rounded-full bg-emerald-600" />
              </span>
              {t("trip.liveLocation.sharingBar", { minutes: minutesLeft })}
            </p>
            <Button
              size="sm"
              variant="outline"
              onClick={stopSharing}
              disabled={actions.stopSharing.isPending}
            >
              {t("trip.liveLocation.stop")}
            </Button>
          </div>
        )}

        <div className="grid md:grid-cols-[1fr_340px]">
          <div className="relative h-[380px] md:h-[560px]">
            <GroupMap
              members={views}
              meetup={meetup}
              routeLines={routeLines}
              youLabel={t("trip.liveLocation.you")}
              selectedUserId={selectedUserId}
              onSelectMember={setSelectedUserId}
              pickMode={pickMode}
              pickedPoint={pickedPoint}
              onPickPoint={(point) => {
                setPickedPoint(point);
                setPickedAddress(null);
              }}
              focusPoint={focusPoint}
            />
            {pickMode && (
              <p className="pointer-events-none absolute inset-x-0 top-3 mx-auto w-fit rounded-full bg-black/70 px-4 py-1.5 text-xs font-semibold text-white">
                {t("trip.liveLocation.pickHint")}
              </p>
            )}
          </div>

          <aside className="max-h-[560px] space-y-4 overflow-y-auto border-t p-4 md:border-l md:border-t-0">
            {disabled ? (
              <p className="text-sm text-muted-foreground">{t("trip.liveLocation.disabled")}</p>
            ) : snapshotQuery.isError && !snapshot ? (
              <div className="space-y-2 text-sm">
                <p className="text-muted-foreground">{t("trip.liveLocation.loadError")}</p>
                <Button size="sm" variant="outline" onClick={() => void snapshotQuery.refetch()}>
                  {t("common.retry")}
                </Button>
              </div>
            ) : (
              <>
                {senderMessage && (
                  <p role="alert" className="rounded-xl bg-amber-50 px-3 py-2 text-xs text-amber-800">
                    {senderMessage}
                  </p>
                )}

                {!sharing && !consentOpen && (
                  <Button className="w-full gap-2" onClick={() => setConsentOpen(true)}>
                    <Navigation className="size-4" />
                    {t("trip.liveLocation.share")}
                  </Button>
                )}

                {!sharing && consentOpen && (
                  <section className="space-y-3 rounded-xl border p-3">
                    <h3 className="text-sm font-bold">{t("trip.liveLocation.consentTitle")}</h3>
                    <ul className="list-disc space-y-1 pl-4 text-xs text-muted-foreground">
                      <li>{t("trip.liveLocation.consentWho")}</li>
                      <li>{t("trip.liveLocation.consentDuration")}</li>
                      <li>{t("trip.liveLocation.consentNoHistory")}</li>
                      <li>{t("trip.liveLocation.consentProvider")}</li>
                    </ul>
                    <div>
                      <p className="mb-1.5 text-xs font-semibold">{t("trip.liveLocation.duration")}</p>
                      <div className="flex gap-2">
                        {DURATIONS.map((minutes) => (
                          <button
                            key={minutes}
                            type="button"
                            aria-pressed={duration === minutes}
                            onClick={() => setDuration(minutes)}
                            className={cn(
                              "flex-1 rounded-lg border px-2 py-1.5 text-xs font-semibold",
                              duration === minutes
                                ? "border-primary bg-primary/10 text-primary"
                                : "hover:bg-muted",
                            )}
                          >
                            {t("trip.liveLocation.durationOption", { minutes })}
                          </button>
                        ))}
                      </div>
                    </div>
                    <div className="flex gap-2">
                      <Button
                        className="flex-1"
                        onClick={startSharing}
                        disabled={actions.startSharing.isPending}
                      >
                        {t("trip.liveLocation.start")}
                      </Button>
                      <Button variant="outline" onClick={() => setConsentOpen(false)}>
                        {t("common.cancel")}
                      </Button>
                    </div>
                  </section>
                )}

                {meetup && (
                  <section className="space-y-3 rounded-2xl border border-primary/25 bg-primary/5 p-3.5">
                    <div className="flex items-start gap-2.5">
                      <span className="mt-0.5 flex size-8 shrink-0 items-center justify-center rounded-full bg-primary text-primary-foreground">
                        <Flag className="size-4" />
                      </span>
                      <div className="min-w-0 flex-1">
                        <h3 className="truncate text-sm font-bold">
                          {meetup.label ?? t("trip.liveLocation.flagTitle")}
                        </h3>
                        <p className="text-xs text-muted-foreground">
                          {t("trip.liveLocation.flagBy", { name: nameOf(meetup.setByUserId) })} ·{" "}
                          {t(`trip.liveLocation.${meetup.travelMode}`)}
                        </p>
                      </div>
                      <Button
                        size="icon"
                        variant="ghost"
                        className="size-8 shrink-0 text-destructive hover:bg-destructive/10 hover:text-destructive"
                        aria-label={t("trip.liveLocation.removeFlag")}
                        title={t("trip.liveLocation.removeFlag")}
                        onClick={removeFlag}
                        disabled={actions.clearMeetup.isPending}
                      >
                        <Trash2 className="size-4" />
                      </Button>
                    </div>
                    <div className="grid grid-cols-2 gap-2">
                      <Button size="sm" variant="outline" className="gap-1.5" onClick={focusFlag}>
                        <MapPin className="size-3.5" />
                        {t("trip.liveLocation.viewFlag")}
                      </Button>
                      <Button
                        size="sm"
                        variant={showRoutes ? "default" : "outline"}
                        className="gap-1.5"
                        aria-pressed={showRoutes}
                        onClick={() => setShowRoutes((value) => !value)}
                      >
                        <Route className="size-3.5" />
                        {showRoutes ? t("trip.liveLocation.routes.hide") : t("trip.liveLocation.routes.show")}
                      </Button>
                    </div>
                  </section>
                )}

                {!pickMode ? (
                  <Button variant="outline" className="w-full gap-2" onClick={() => setPickMode(true)}>
                    <Flag className="size-4" />
                    {t("trip.liveLocation.plantFlag")}
                  </Button>
                ) : (
                  <section className="space-y-3 rounded-xl border p-3">
                    <AddressSearch near={self ? { lat: self.lat, lng: self.lng } : null} onSelect={pickAddress} />
                    {pickedAddress && (
                      <p className="flex items-start gap-1.5 rounded-lg bg-primary/5 px-2.5 py-1.5 text-xs">
                        <MapPin aria-hidden className="mt-0.5 size-3.5 shrink-0 text-primary" />
                        <span>{t("trip.liveLocation.search.picked", { address: pickedAddress })}</span>
                      </p>
                    )}
                    <p className="text-xs text-muted-foreground">{t("trip.liveLocation.pickHint")}</p>
                    {self && (
                      <Button
                        size="sm"
                        variant="outline"
                        className="gap-1.5"
                        onClick={() => setPickedPoint({ lat: self.lat, lng: self.lng })}
                      >
                        <MapPin className="size-3.5" />
                        {t("trip.liveLocation.useMyLocation")}
                      </Button>
                    )}
                    <Input
                      value={flagLabel}
                      maxLength={60}
                      onChange={(event) => {
                        setFlagLabel(event.target.value);
                        setLabelTouched(true);
                      }}
                      placeholder={t("trip.liveLocation.flagLabelPlaceholder")}
                    />
                    <div>
                      <p className="mb-1.5 text-xs font-semibold">{t("trip.liveLocation.travelMode")}</p>
                      <div className="flex gap-2">
                        {MODES.map((mode) => (
                          <button
                            key={mode}
                            type="button"
                            aria-pressed={travelMode === mode}
                            onClick={() => setTravelMode(mode)}
                            className={cn(
                              "flex-1 rounded-lg border px-2 py-1.5 text-xs font-semibold",
                              travelMode === mode
                                ? "border-primary bg-primary/10 text-primary"
                                : "hover:bg-muted",
                            )}
                          >
                            {t(`trip.liveLocation.${mode}`)}
                          </button>
                        ))}
                      </div>
                    </div>
                    <div className="flex gap-2">
                      <Button
                        className="flex-1"
                        onClick={sendFlag}
                        disabled={!pickedPoint || actions.setMeetup.isPending}
                      >
                        {t("trip.liveLocation.sendFlag", { count: recipients })}
                      </Button>
                      <Button variant="outline" onClick={resetFlagForm}>
                        {t("common.cancel")}
                      </Button>
                    </div>
                  </section>
                )}

                <div>
                  <h3 className="mb-2 text-xs font-bold uppercase tracking-wide text-muted-foreground">
                    {t("trip.liveLocation.listTitle")}
                  </h3>
                  <MemberList
                    views={views}
                    selectedUserId={selectedUserId}
                    onSelect={setSelectedUserId}
                  />
                </div>
              </>
            )}
          </aside>
        </div>
      </DialogContent>
    </Dialog>
  );
}
