"use client";

import * as React from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  BedDouble,
  Compass,
  ExternalLink,
  Plus,
  RefreshCw,
  Sparkles,
  Store,
  Utensils,
  Building2,
  Layers,
  MapPin,
  Eye,
  BadgeCheck,
  Car,
  CalendarDays,
} from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Spinner } from "@/components/ui/spinner";
import { useTranslation } from "@/i18n";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import { isUserPartner } from "@/features/auth/utils/role-helpers";
import { useAuthStore } from "@/features/auth/store/use-auth-store";
import { getPartnerContext } from "../services/partner-api";
import type { BusinessDetailDto } from "../types";

export function PartnerServicesHubView() {
  const router = useRouter();
  const { t } = useTranslation();
  const user = useAuthStore((state) => state.user);
  const isAuthLoading = useAuthStore((state) => state.isLoading);
  const isPartner = isUserPartner(user);

  const [businesses, setBusinesses] = React.useState<BusinessDetailDto[]>([]);
  const [loading, setLoading] = React.useState(true);
  const [error, setError] = React.useState<string | null>(null);
  const requestVersion = React.useRef(0);

  const loadBusinesses = React.useCallback(async () => {
    const version = ++requestVersion.current;
    setLoading(true);
    setError(null);
    try {
      const context = await getPartnerContext();
      if (version === requestVersion.current) {
        const list = Array.isArray(context.businesses) ? context.businesses : [];
        setBusinesses(list);
      }
    } catch (err: unknown) {
      if (version === requestVersion.current) {
        setError(getSafeErrorMessage(err, t("partner.hub.loadBusinessesError")));
      }
    } finally {
      if (version === requestVersion.current) setLoading(false);
    }
  }, [t]);

  React.useEffect(() => {
    if (isAuthLoading) return;
    if (!isPartner) {
      requestVersion.current += 1;
      router.replace("/partner");
      return;
    }
    void Promise.resolve().then(() => loadBusinesses());
    return () => {
      requestVersion.current += 1;
    };
  }, [isAuthLoading, isPartner, user?.id, loadBusinesses, router]);

  if (!isAuthLoading && !isPartner) return null;

  if (loading) {
    return (
      <main className="container mx-auto flex min-h-[50vh] max-w-6xl flex-col items-center justify-center gap-3 px-4 py-12">
        <Spinner className="h-8 w-8 text-primary" />
        <p className="text-sm text-muted-foreground">{t("partner.hub.loadingServices")}</p>
      </main>
    );
  }

  if (error) {
    return (
      <main className="container mx-auto max-w-6xl px-4 py-8">
        <div role="alert" className="flex flex-col gap-3 rounded-xl border border-destructive/30 bg-destructive/5 p-6 sm:flex-row sm:items-center sm:justify-between">
          <p className="text-sm text-destructive">{error}</p>
          <Button variant="outline" size="sm" onClick={() => void loadBusinesses()}>
            <RefreshCw className="mr-1.5 h-4 w-4" /> {t("common.retry")}
          </Button>
        </div>
      </main>
    );
  }

  if (businesses.length === 0) {
    return (
      <main className="container mx-auto max-w-5xl px-4 py-12">
        <Card className="border-border shadow-sm">
          <CardContent className="flex flex-col items-center gap-4 py-16 text-center">
            <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-primary/10 text-primary">
              <Store className="h-7 w-7" />
            </div>
            <div className="max-w-md space-y-1.5">
              <h2 className="text-xl font-bold text-foreground">{t("partner.hub.noBusinessesTitle")}</h2>
              <p className="text-sm text-muted-foreground">
                {t("partner.hub.noBusinessesDesc")}
              </p>
            </div>
            <Button asChild className="mt-2 gap-2">
              <Link href="/partner">
                <Plus className="h-4 w-4" /> {t("partner.hub.registerBusinessCta")}
              </Link>
            </Button>
          </CardContent>
        </Card>
      </main>
    );
  }

  return (
    <main className="container mx-auto max-w-6xl space-y-8 px-4 py-6 sm:py-8">
      {/* Header */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between border-b border-border/60 pb-6">
        <div className="space-y-1">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-primary/10 text-primary">
              <Layers className="h-5 w-5" />
            </div>
            <h1 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              {t("partner.hub.servicesTitle")}
            </h1>
          </div>
          <p className="text-sm text-muted-foreground">
            {t("partner.hub.servicesSubtitle")}
          </p>
        </div>
        <div className="flex items-center gap-2 flex-wrap">
          <Button asChild variant="outline" size="sm" className="h-9 text-xs gap-1.5">
            <Link href="/partner">
              <Store className="h-3.5 w-3.5" /> {t("partner.hub.navBusinesses")}
            </Link>
          </Button>
          <Button asChild variant="outline" size="sm" className="h-9 text-xs gap-1.5">
            <Link href="/partner/bookings">
              <CalendarDays className="h-3.5 w-3.5" /> {t("partner.hub.navBookings")}
            </Link>
          </Button>
        </div>
      </div>

      {/* List of Businesses with Dedicated Catalog Actions */}
      <div className="grid gap-5">
        {businesses.map((business) => {
          const kind = business.kind;
          const address = (business.draftProfile?.addressLine as string) || t("partner.hub.addressNotUpdated");
          const city = (business.draftProfile?.city as string) || "";
          const fullLocation = city ? `${address}, ${city}` : address;
          const previewHref =
            kind === "RESTAURANT"
              ? `/restaurants/${business.id}`
              : kind === "HOTEL"
              ? `/hotels/${business.id}`
              : kind === "RENTAL_SERVICE"
              ? `/rentals/${business.id}`
              : `/guides/${business.id}`;

          return (
            <Card key={business.id} className="overflow-hidden rounded-2xl border-border/80 shadow-2xs hover:border-border transition-colors">
              <CardHeader className="bg-muted/25 pb-4 border-b border-border/40">
                <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                  <div className="space-y-1 min-w-0 flex-1">
                    <div className="flex items-center gap-2.5 flex-wrap">
                      {kind === "HOTEL" && <Building2 className="h-5 w-5 text-blue-500 shrink-0" />}
                      {kind === "RESTAURANT" && <Utensils className="h-5 w-5 text-amber-500 shrink-0" />}
                      {kind === "TOUR_GUIDE" && <Compass className="h-5 w-5 text-emerald-500 shrink-0" />}
                      {kind === "RENTAL_SERVICE" && <Car className="h-5 w-5 text-teal-500 shrink-0" />}
                      <CardTitle className="text-base sm:text-lg font-bold text-foreground truncate">
                        {business.displayName}
                      </CardTitle>
                      <Badge variant="outline" className="text-xs font-medium whitespace-nowrap shrink-0">
                        {kind === "HOTEL"
                          ? t("partner.hub.kindHotel")
                          : kind === "RESTAURANT"
                          ? t("partner.hub.kindRestaurant")
                          : kind === "RENTAL_SERVICE"
                          ? t("partner.hub.kindRentalService")
                          : t("partner.hub.kindTourGuide")}
                      </Badge>
                    </div>
                    <div className="flex items-center gap-1.5 text-xs text-muted-foreground">
                      <MapPin className="h-3.5 w-3.5 text-muted-foreground/80 shrink-0" />
                      <span className="truncate">{fullLocation}</span>
                    </div>
                  </div>

                  {/* Public Preview & Direct Bookings Links */}
                  <div className="flex items-center gap-2 shrink-0 flex-wrap">
                    <Button asChild variant="outline" size="sm" className="h-8 text-xs gap-1.5">
                      <Link href={`/partner/bookings?businessId=${business.id}`}>
                        <CalendarDays className="h-3.5 w-3.5" /> {t("partner.hub.businessBookings")}
                      </Link>
                    </Button>
                    <Button asChild variant="outline" size="sm" className="h-8 text-xs gap-1.5">
                      <Link href={previewHref} target="_blank">
                        <Eye className="h-3.5 w-3.5" /> {t("partner.hub.viewGuestPage")} <ExternalLink className="h-3 w-3 opacity-60" />
                      </Link>
                    </Button>
                  </div>
                </div>
              </CardHeader>

              <CardContent className="p-6">
                {/* Specific Catalog Details by Kind */}
                {kind === "RESTAURANT" && (
                  <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-xl border border-border/60 bg-card p-4">
                    <div className="flex items-start gap-3">
                      <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-amber-500/10 text-amber-600 dark:text-amber-400">
                        <Utensils className="h-5 w-5" />
                      </div>
                      <div className="space-y-1">
                        <h4 className="text-sm font-semibold text-foreground">
                          {t("partner.hub.restaurantCardTitle")}
                        </h4>
                        <p className="text-xs text-muted-foreground">
                          {t("partner.hub.restaurantCardDesc")}
                        </p>
                      </div>
                    </div>
                    <Button asChild className="shrink-0 gap-1.5">
                      <Link href={`/partner/businesses/${business.id}/restaurant-menu`}>
                        <Utensils className="h-4 w-4" /> {t("partner.hub.restaurantCardCta")}
                      </Link>
                    </Button>
                  </div>
                )}

                {kind === "HOTEL" && (
                  <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-xl border border-border/60 bg-card p-4">
                    <div className="flex items-start gap-3">
                      <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-blue-500/10 text-blue-600 dark:text-blue-400">
                        <BedDouble className="h-5 w-5" />
                      </div>
                      <div className="space-y-1">
                        <h4 className="text-sm font-semibold text-foreground">
                          {t("partner.hub.hotelCardTitle")}
                        </h4>
                        <p className="text-xs text-muted-foreground">
                          {t("partner.hub.hotelCardDesc")}
                        </p>
                      </div>
                    </div>
                    <Button asChild className="shrink-0 gap-1.5">
                      <Link href={`/partner/businesses/${business.id}/hotel`}>
                        <BedDouble className="h-4 w-4" /> {t("partner.hub.hotelCardCta")}
                      </Link>
                    </Button>
                  </div>
                )}

                {kind === "TOUR_GUIDE" && (
                  <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-xl border border-border/60 bg-card p-4">
                    <div className="flex items-start gap-3">
                      <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-emerald-500/10 text-emerald-600 dark:text-emerald-400">
                        <Compass className="h-5 w-5" />
                      </div>
                      <div className="space-y-1">
                        <h4 className="text-sm font-semibold text-foreground">
                          {t("partner.hub.guideCardTitle")}
                        </h4>
                        <p className="text-xs text-muted-foreground">
                          {t("partner.hub.guideCardDesc")}
                        </p>
                      </div>
                    </div>
                    <div className="flex flex-wrap items-center gap-2 shrink-0">
                      <Button asChild variant="default" className="gap-1.5">
                        <Link href={`/partner/businesses/${business.id}/guide-promotions`}>
                          <Compass className="h-4 w-4" /> {t("partner.hub.guideCardCta")}
                        </Link>
                      </Button>
                      <Button asChild variant="outline" className="gap-1.5">
                        <Link href={`/partner/businesses/${business.id}/guide-inquiries`}>
                          {t("partner.hub.guideInquiriesCta")}
                        </Link>
                      </Button>
                    </div>
                  </div>
                )}

                {kind === "RENTAL_SERVICE" && (
                  <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-xl border border-border/60 bg-card p-4">
                    <div className="flex items-start gap-3">
                      <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-teal-500/10 text-teal-600 dark:text-teal-400">
                        <Car className="h-5 w-5" />
                      </div>
                      <div className="space-y-1">
                        <h4 className="text-sm font-semibold text-foreground">
                          {t("partner.hub.rentalCardTitle")}
                        </h4>
                        <p className="text-xs text-muted-foreground">
                          {t("partner.hub.rentalCardDesc")}
                        </p>
                      </div>
                    </div>
                    <Button asChild className="shrink-0 gap-1.5 bg-teal-600 hover:bg-teal-700 text-white">
                      <Link href={`/partner/businesses/${business.id}/rentals`}>
                        <Car className="h-4 w-4" /> {t("partner.hub.rentalCardCta")}
                      </Link>
                    </Button>
                  </div>
                )}
              </CardContent>
            </Card>
          );
        })}
      </div>

      {/* Bottom Growth Card */}
      <Card className="border border-border/80 bg-gradient-to-br from-amber-500/5 via-primary/5 to-transparent shadow-xs">
        <CardContent className="flex flex-col gap-4 p-6 sm:flex-row sm:items-center sm:justify-between">
          <div className="space-y-1.5">
            <div className="flex items-center gap-2">
              <BadgeCheck className="h-5 w-5 text-amber-600 dark:text-amber-400" />
              <h3 className="text-base font-bold text-foreground">
                {t("partner.hub.growthBannerTitle")}
              </h3>
            </div>
            <p className="text-xs text-muted-foreground max-w-2xl leading-relaxed">
              {t("partner.hub.growthBannerDesc")}
            </p>
          </div>
          <Button asChild className="shrink-0 gap-2 bg-amber-600 text-white hover:bg-amber-700 dark:bg-amber-500 dark:hover:bg-amber-600">
            <Link href="/partner/subscription">
              <Sparkles className="h-4 w-4" /> {t("partner.hub.growthBannerCta")}
            </Link>
          </Button>
        </CardContent>
      </Card>
    </main>
  );
}
