"use client";

import * as React from "react";
import Image from "next/image";
import { Link2, Sparkles, CheckCircle2, ArrowRight } from "lucide-react";
import { Card } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { useTranslation } from "@/i18n";
import type { Place } from "@/features/places";
import { PlacePhotoFallback } from "@/features/places/components/place-photo-fallback";
import type { SocialPost } from "@/features/social-post/types";
import {
  getLandingPlacePhotoUrl,
  pickSafeDisplayImageUrl,
} from "../services/landing-api";

interface LandingInspirationProps {
  featuredTripShare?: SocialPost | null;
  featuredPlace?: Place | null;
  isLoading?: boolean;
  onSelectPlace?: (place: Place) => void;
  onOpenAuthModal?: (mode: "signin" | "signup", returnUrl?: string) => void;
}

export function LandingInspiration({
  featuredTripShare = null,
  featuredPlace = null,
  isLoading = false,
  onSelectPlace,
  onOpenAuthModal,
}: LandingInspirationProps) {
  const { t } = useTranslation();
  const [failedSrc, setFailedSrc] = React.useState<string | null>(null);

  const shareCoverUrl = React.useMemo(() => {
    const tripCover = pickSafeDisplayImageUrl(
      featuredTripShare?.trip?.coverImageUrl,
    );
    if (tripCover) return tripCover;
    const postMedia = pickSafeDisplayImageUrl(featuredTripShare?.mediaUrls?.[0]);
    if (postMedia) return postMedia;
    return getLandingPlacePhotoUrl(featuredPlace);
  }, [featuredTripShare, featuredPlace]);

  const cardTitle =
    featuredTripShare?.trip?.name ||
    featuredPlace?.name ||
    t("landing.inspiration.featuredFallback");
  const cardLocation =
    featuredTripShare?.trip?.destinationName ||
    featuredPlace?.city ||
    featuredPlace?.address ||
    t("landing.inspiration.countryFallback");
  const sourceText = featuredTripShare?.trip?.tripId
    ? `tripsense.app/community/trips/${featuredTripShare.trip.tripId}`
    : featuredPlace?.id
      ? `tripsense.app/explore?place=${featuredPlace.id}`
      : "tripsense.app/explore";

  return (
    <section className="py-16 md:py-24 bg-accent/40 border-y border-border/50">
      <div className="container max-w-7xl mx-auto px-4 sm:px-6">
        <div className="grid grid-cols-1 md:grid-cols-2 gap-12 items-center">
          {/* Left Column Text */}
          <div className="space-y-6">
            <Badge
              variant="secondary"
              className="px-3.5 py-1 text-xs font-semibold rounded-full"
            >
              {t("landing.inspiration.badge")}
            </Badge>

            <h2 className="text-3xl sm:text-5xl font-bold tracking-tight text-foreground leading-tight">
              {t("landing.inspiration.titleLine1")} <br />
              {t("landing.inspiration.titleLine2")}
            </h2>

            <p className="text-base sm:text-lg text-muted-foreground leading-relaxed">
              {t("landing.inspiration.subtitle")}
            </p>

            <div className="space-y-3 pt-2">
              <div className="flex items-center gap-3 text-sm font-medium text-foreground">
                <CheckCircle2 className="h-5 w-5 text-primary shrink-0" />
                <span>{t("landing.inspiration.bullet1")}</span>
              </div>
              <div className="flex items-center gap-3 text-sm font-medium text-foreground">
                <CheckCircle2 className="h-5 w-5 text-primary shrink-0" />
                <span>{t("landing.inspiration.bullet2")}</span>
              </div>
              <div className="flex items-center gap-3 text-sm font-medium text-foreground">
                <CheckCircle2 className="h-5 w-5 text-primary shrink-0" />
                <span>{t("landing.inspiration.bullet3")}</span>
              </div>
            </div>

            <div className="pt-4">
              <Button
                onClick={() => onOpenAuthModal?.("signup", "/ai-planner")}
                className="rounded-full gap-2 px-6 py-5 text-sm font-semibold"
              >
                <span>{t("landing.inspiration.cta")}</span>
                <ArrowRight className="h-4 w-4" />
              </Button>
            </div>
          </div>

          {/* Right Column Interactive Visual Card */}
          <div className="relative">
            <Card
              onClick={() => {
                if (featuredTripShare) {
                  onOpenAuthModal?.("signin", "/community");
                } else if (featuredPlace) {
                  onSelectPlace?.(featuredPlace);
                } else {
                  onOpenAuthModal?.("signup", "/ai-planner");
                }
              }}
              className="p-6 rounded-3xl border border-border bg-card shadow-xl space-y-6 cursor-pointer hover:shadow-2xl transition-shadow"
            >
              <div className="flex items-center gap-3 p-3 rounded-xl bg-muted/70 border border-border/60 text-xs text-muted-foreground">
                <Link2 className="h-4 w-4 text-primary shrink-0" />
                <span className="truncate">{sourceText}</span>
                <Badge
                  variant="outline"
                  className="ml-auto text-micro shrink-0 bg-background"
                >
                  {t("landing.inspiration.importedBadge")}
                </Badge>
              </div>

              {isLoading ? (
                <Skeleton className="aspect-[16/10] w-full rounded-2xl" />
              ) : (
                <div className="relative aspect-[16/10] w-full rounded-2xl overflow-hidden bg-muted">
                  {shareCoverUrl && failedSrc !== shareCoverUrl ? (
                    <Image
                      src={shareCoverUrl}
                      alt={cardTitle}
                      fill
                      unoptimized
                      sizes="(max-width: 768px) 100vw, 560px"
                      onError={() => setFailedSrc(shareCoverUrl)}
                      className="object-cover"
                    />
                  ) : (
                    <PlacePhotoFallback
                      primaryType={featuredPlace?.primaryType}
                      categories={featuredPlace?.categories}
                      variant="card"
                    />
                  )}
                  <div className="absolute bottom-3 left-3 right-3 p-3 rounded-xl bg-background/90 backdrop-blur border border-border/80 shadow-lg flex items-center justify-between gap-2">
                    <div className="text-xs min-w-0">
                      <p className="font-bold text-foreground truncate">
                        {cardTitle}
                      </p>
                      <p className="text-muted-foreground truncate">
                        {cardLocation}
                      </p>
                    </div>
                    <Badge
                      variant="default"
                      className="gap-1 text-xs px-2.5 py-1 rounded-lg shrink-0"
                    >
                      <Sparkles className="h-3 w-3 text-amber-200" />
                      <span>{t("landing.inspiration.matchedBadge")}</span>
                    </Badge>
                  </div>
                </div>
              )}
            </Card>
          </div>
        </div>
      </div>
    </section>
  );
}
