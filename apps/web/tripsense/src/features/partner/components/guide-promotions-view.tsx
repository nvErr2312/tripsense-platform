"use client";

import * as React from "react";
import Link from "next/link";
import {
  FileText,
  Plus,
  ArrowLeft,
  Share2,
  CheckCircle,
  Clock,
  Send,
  Eye,
  ExternalLink,
  RefreshCw,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent, CardFooter, CardHeader } from "@/components/ui/card";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Textarea } from "@/components/ui/textarea";
import { useTranslation } from "@/i18n";
import {
  createGuidePromotion,
  getBusinessDetail,
  getGuidePromotions,
  getGuideTaxonomy,
  submitGuidePromotion,
  updateCommunityPublication,
} from "../services/partner-api";
import type {
  BusinessDetailDto,
  CreateGuidePromotionDraftRequest,
  GuidePromotionDto,
  GuideTaxonomyData,
  IndicativePriceUnit,
} from "../types";

interface GuidePromotionsViewProps {
  businessId: string;
}

function formatPriceUnit(
  unit: string | undefined,
  t: (key: string, params?: Record<string, string | number>) => string,
): string {
  switch (unit) {
    case "PERSON":
    case "PER_PERSON":
      return t("partner.guides.unitPerson");
    case "GROUP":
    case "PER_GROUP":
      return t("partner.guides.unitGroup");
    case "HOUR":
    case "PER_HOUR":
      return t("partner.guides.unitHour");
    case "DAY":
    case "PER_DAY":
      return t("partner.guides.unitDay");
    default:
      return unit || t("partner.guides.unitTrip");
  }
}

export function GuidePromotionsView({ businessId }: GuidePromotionsViewProps) {
  const { t, locale } = useTranslation();
  const [business, setBusiness] = React.useState<BusinessDetailDto | null>(null);
  const [promotions, setPromotions] = React.useState<GuidePromotionDto[]>([]);
  const [taxonomy, setTaxonomy] = React.useState<GuideTaxonomyData | null>(null);
  const [loading, setLoading] = React.useState(true);
  const [error, setError] = React.useState<string | null>(null);
  const [createModalOpen, setCreateModalOpen] = React.useState(false);

  // Form State
  const [title, setTitle] = React.useState("");
  const [summary, setSummary] = React.useState("");
  const [areaId, setAreaId] = React.useState("hoi-an");
  const [selectedTopics, setSelectedTopics] = React.useState<string[]>(["heritage"]);
  const [selectedSkills, setSelectedSkills] = React.useState<string[]>(["storytelling"]);
  const [experienceDuration, setExperienceDuration] = React.useState(() => t("partner.guides.defaultDuration"));
  const [priceAmount, setPriceAmount] = React.useState<number>(500000);
  const [priceUnit, setPriceUnit] = React.useState<IndicativePriceUnit>("PERSON");
  const [coverImageRef, setCoverImageRef] = React.useState("");
  const [submitting, setSubmitting] = React.useState(false);
  const [formError, setFormError] = React.useState<string | null>(null);

  const loadAll = React.useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const [b, list, tax] = await Promise.all([
        getBusinessDetail(businessId),
        getGuidePromotions(businessId),
        getGuideTaxonomy().catch(() => null),
      ]);
      setBusiness(b);
      setPromotions(list || []);
      setTaxonomy(tax);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : t("partner.guides.loadPromotionsFailed"));
    } finally {
      setLoading(false);
    }
  }, [businessId, t]);

  React.useEffect(() => {
    loadAll();
  }, [loadAll]);

  const handleCreateDraft = async () => {
    if (!title.trim() || !summary.trim()) {
      setFormError(t("partner.guides.promotionRequiredFields"));
      return;
    }

    try {
      setSubmitting(true);
      setFormError(null);
      const normalizedPriceUnit: IndicativePriceUnit =
        priceUnit.startsWith("PER_")
          ? (priceUnit.replace("PER_", "") as IndicativePriceUnit)
          : priceUnit;

      const req: CreateGuidePromotionDraftRequest = {
        title: title.trim(),
        summary: summary.trim(),
        areaId,
        topicIds: selectedTopics,
        skillIds: selectedSkills,
        experienceDuration,
        indicativePriceAmount: priceAmount,
        indicativePriceCurrency: "VND",
        indicativePriceUnit: normalizedPriceUnit,
        coverImageRef: coverImageRef.trim() || undefined,
        inclusions: [
          t("partner.guides.promoDefaultInclusionGuide"),
          t("partner.guides.promoDefaultInclusionWater"),
        ],
        exclusions: [
          t("partner.guides.promoDefaultExclusionPersonal"),
          t("partner.guides.promoDefaultExclusionTickets"),
        ],
      };

      const created = await createGuidePromotion(businessId, req);

      // Auto submit draft for review if created and business profile is approved
      if (created.currentRevision && business?.approvedRevisionId) {
        try {
          await submitGuidePromotion(businessId, created.id, {
            expectedVersion: created.version,
            expectedRevisionId: created.currentRevision.id,
          });
        } catch (subErr) {
          console.warn("Could not auto-submit promotion:", subErr);
        }
      }

      setCreateModalOpen(false);
      setTitle("");
      setSummary("");
      loadAll();
    } catch (err: unknown) {
      setFormError(err instanceof Error ? err.message : t("partner.guides.createPromotionFailed"));
    } finally {
      setSubmitting(false);
    }
  };

  const handleToggleCommunity = async (promo: GuidePromotionDto) => {
    try {
      const nextEnabled = !promo.communityEnabled;
      if (!promo.approvedRevisionId) {
        alert(t("partner.guides.approvalRequiredForCommunity"));
        return;
      }

      const res = await updateCommunityPublication(businessId, promo.id, {
        expectedVersion: promo.version,
        expectedRevisionId: promo.approvedRevisionId,
        enabled: nextEnabled,
      });

      setPromotions((prev) =>
        prev.map((p) =>
          p.id === promo.id
            ? {
                ...p,
                communityEnabled: res.desiredEnabled,
                communityPostId: res.postId,
                distributionVersion: res.distributionVersion,
              }
            : p,
        ),
      );
    } catch (err: unknown) {
      alert(err instanceof Error ? err.message : t("partner.guides.updateDistributionFailed"));
    }
  };

  const numberLocale = locale === "vi" ? "vi-VN" : "en-US";

  return (
    <div className="container mx-auto max-w-7xl px-4 py-8 space-y-6">
      {/* Navigation & Header */}
      <div>
        <Button asChild variant="ghost" size="sm" className="mb-3 -ml-2 text-muted-foreground">
          <Link href="/partner">
            <ArrowLeft className="mr-1.5 h-4 w-4" /> {t("partner.guides.backToPartnerHub")}
          </Link>
        </Button>

        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div>
            <h1 className="text-2xl font-bold tracking-tight text-foreground sm:text-3xl">
              {t("partner.guides.promotionsTitle")}
            </h1>
            <p className="text-sm text-muted-foreground mt-1">
              {t("partner.guides.businessLabel")}{" "}
              <span className="font-semibold text-foreground">{business?.displayName || "..."}</span>
            </p>
          </div>

          <div className="flex items-center gap-2">
            <Button variant="outline" size="sm" onClick={loadAll} disabled={loading}>
              <RefreshCw className={`mr-1.5 h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} /> {t("common.refresh")}
            </Button>
            <Button size="sm" onClick={() => setCreateModalOpen(true)}>
              <Plus className="mr-1.5 h-4 w-4" /> {t("partner.guides.createPromotionButton")}
            </Button>
          </div>
        </div>
      </div>

      {error && (
        <div className="rounded-lg bg-destructive/10 p-4 text-sm text-destructive">
          {error}
        </div>
      )}

      {loading ? (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          {[1, 2].map((i) => (
            <div key={i} className="h-64 animate-pulse rounded-xl border border-border/60 bg-muted/40" />
          ))}
        </div>
      ) : promotions.length === 0 ? (
        <div className="flex flex-col items-center justify-center rounded-2xl border border-dashed border-border p-12 text-center bg-card/40">
          <div className="flex h-12 w-12 items-center justify-center rounded-full bg-primary/10 text-primary mb-3">
            <FileText className="h-6 w-6" />
          </div>
          <h3 className="text-base font-semibold text-foreground mb-1">{t("partner.guides.emptyPromotionsTitle")}</h3>
          <p className="text-sm text-muted-foreground max-w-sm mb-5">
            {t("partner.guides.emptyPromotionsDesc")}
          </p>
          <Button onClick={() => setCreateModalOpen(true)}>
            <Plus className="mr-1.5 h-4 w-4" /> {t("partner.guides.createFirstPromotionButton")}
          </Button>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
          {promotions.map((promo) => {
            const rev = promo.currentRevision;
            const isApproved = !!promo.approvedRevisionId;

            return (
              <Card key={promo.id} className="flex flex-col overflow-hidden border-border/80 hover:shadow-md transition-all">
                <CardHeader className="p-5 pb-3">
                  <div className="flex items-start justify-between gap-2">
                    <h3 className="font-semibold text-foreground text-base tracking-tight line-clamp-1">
                      {rev?.title || t("partner.guides.untitledPromotion")}
                    </h3>

                    {isApproved ? (
                      <Badge variant="outline" className="border-emerald-500/30 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 text-[11px]">
                        <CheckCircle className="mr-1 h-3 w-3" /> {t("partner.guides.statusApproved")}
                      </Badge>
                    ) : (
                      <Badge variant="secondary" className="text-[11px]">
                        <Clock className="mr-1 h-3 w-3" /> {t("partner.guides.statusPendingReview")}
                      </Badge>
                    )}
                  </div>

                  <p className="text-xs text-muted-foreground mt-1 line-clamp-2">
                    {rev?.summary}
                  </p>
                </CardHeader>

                <CardContent className="flex-1 px-5 py-2 space-y-3">
                  <div className="flex flex-wrap gap-1.5">
                    <Badge variant="secondary" className="text-micro">
                      {t("partner.guides.areaBadge", { area: rev?.areaId || "" })}
                    </Badge>
                    {rev?.experienceDuration && (
                      <Badge variant="outline" className="text-micro">
                        {rev.experienceDuration}
                      </Badge>
                    )}
                    {rev?.indicativePriceAmount && (
                      <Badge variant="outline" className="text-micro font-semibold text-primary">
                        {rev.indicativePriceAmount.toLocaleString(numberLocale)} VND / {formatPriceUnit(rev.indicativePriceUnit, t)}
                      </Badge>
                    )}
                  </div>

                  {/* Community Distribution status (§7) */}
                  <div className="rounded-lg border border-border/60 bg-muted/30 p-3 text-xs space-y-2">
                    <div className="flex items-center justify-between">
                      <span className="font-medium text-foreground flex items-center gap-1.5">
                        <Share2 className="h-3.5 w-3.5 text-primary" /> {t("partner.guides.communityDistribution")}
                      </span>
                      <span className={`text-[11px] font-semibold ${promo.communityEnabled ? "text-emerald-600" : "text-muted-foreground"}`}>
                        {promo.communityEnabled ? t("partner.guides.distributionOn") : t("partner.guides.distributionOff")}
                      </span>
                    </div>

                    {promo.communityPostId && (
                      <div className="flex items-center justify-between text-[11px] text-muted-foreground pt-1 border-t border-border/40">
                        <span>{t("partner.guides.communityPostLabel")}</span>
                        <Link
                          href={`/community/posts/${promo.communityPostId}`}
                          className="text-primary hover:underline inline-flex items-center gap-1"
                        >
                          {t("partner.guides.viewPost")} <ExternalLink className="h-3 w-3" />
                        </Link>
                      </div>
                    )}
                  </div>
                </CardContent>

                <CardFooter className="p-4 pt-2 border-t border-border/40 flex items-center justify-between gap-2">
                  <Button
                    variant="outline"
                    size="sm"
                    className="h-8 text-xs flex-1"
                    onClick={() => handleToggleCommunity(promo)}
                    disabled={!isApproved}
                  >
                    {promo.communityEnabled ? t("partner.guides.pauseCommunity") : t("partner.guides.publishCommunity")}
                  </Button>

                  <Button asChild variant="secondary" size="sm" className="h-8 text-xs">
                    <Link href={`/guide-promotions/${promo.id}`}>
                      <Eye className="mr-1 h-3.5 w-3.5" /> {t("partner.guides.viewPage")}
                    </Link>
                  </Button>
                </CardFooter>
              </Card>
            );
          })}
        </div>
      )}

      {/* Create Guide Promotion Modal */}
      <Dialog open={createModalOpen} onOpenChange={setCreateModalOpen}>
        <DialogContent className="sm:max-w-lg">
          <DialogHeader>
            <DialogTitle>{t("partner.guides.createModalTitle")}</DialogTitle>
            <DialogDescription>
              {t("partner.guides.createModalDesc")}
            </DialogDescription>
          </DialogHeader>

          {formError && (
            <div className="rounded-md bg-destructive/10 p-3 text-xs text-destructive">
              {formError}
            </div>
          )}

          <div className="space-y-4 py-2">
            <div>
              <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoTitleLabel")}</label>
              <Input
                placeholder={t("partner.guides.promoTitlePlaceholder")}
                value={title}
                onChange={(e) => setTitle(e.target.value)}
              />
            </div>

            <div>
              <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoSummaryLabel")}</label>
              <Textarea
                rows={3}
                placeholder={t("partner.guides.promoSummaryPlaceholder")}
                value={summary}
                onChange={(e) => setSummary(e.target.value)}
              />
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoAreaLabel")}</label>
                <Input
                  value={areaId}
                  onChange={(e) => setAreaId(e.target.value)}
                  placeholder="hoi-an, da-nang..."
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoDurationLabel")}</label>
                <Input
                  value={experienceDuration}
                  onChange={(e) => setExperienceDuration(e.target.value)}
                  placeholder={t("partner.guides.promoDurationPlaceholder")}
                />
              </div>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoPriceLabel")}</label>
                <Input
                  type="number"
                  value={priceAmount}
                  onChange={(e) => setPriceAmount(Number(e.target.value))}
                />
              </div>
              <div>
                <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoPriceUnitLabel")}</label>
                <select
                  value={priceUnit}
                  onChange={(e) => setPriceUnit(e.target.value as IndicativePriceUnit)}
                  className="w-full h-9 rounded-md border border-input bg-background px-3 text-xs"
                >
                  <option value="PERSON">{t("partner.guides.priceUnitPerson")}</option>
                  <option value="GROUP">{t("partner.guides.priceUnitGroup")}</option>
                  <option value="HOUR">{t("partner.guides.priceUnitHour")}</option>
                  <option value="DAY">{t("partner.guides.priceUnitDay")}</option>
                </select>
              </div>
            </div>

            <div>
              <label className="text-xs font-semibold text-foreground mb-1 block">{t("partner.guides.promoCoverImageLabel")}</label>
              <Input
                placeholder="https://images.unsplash.com/..."
                value={coverImageRef}
                onChange={(e) => setCoverImageRef(e.target.value)}
              />
            </div>
          </div>

          <DialogFooter>
            <Button variant="outline" size="sm" onClick={() => setCreateModalOpen(false)}>
              {t("common.cancel")}
            </Button>
            <Button size="sm" onClick={handleCreateDraft} disabled={submitting}>
              {submitting ? t("common.sending") : t("partner.guides.createAndSubmit")}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
