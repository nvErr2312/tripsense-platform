"use client";

import * as React from "react";
import {
  Building2,
  Utensils,
  Compass,
  Car,
  Check,
  ArrowRight,
  ArrowLeft,
  MapPin,
  Search,
  FileText,
  ShieldAlert,
  CheckCircle2,
  AlertCircle,
  X,
  ExternalLink,
  Loader2,
} from "lucide-react";
import { Button } from "@/components/ui/button";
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
import { Badge } from "@/components/ui/badge";
import { cn } from "@/lib/utils";
import { getAutocomplete, getPlaceDetails } from "@/features/places/services/places-api";
import type { AutocompleteSuggestion, Place } from "@/features/places/types";
import { POPULAR_DESTINATIONS } from "@/features/onboarding/constants";
import { useTranslation } from "@/i18n";
import { getSafeErrorMessage } from "@/services/error-sanitizer";
import {
  createBusinessDraft,
  declareBusinessMaterialChange,
  getBusinessApplications,
  submitBusinessApplication,
  createManagementClaim,
  searchBusinessCandidates,
  updateBusinessDraft,
} from "../services/partner-api";
import type {
  BusinessDetailDto,
  BusinessKind,
  PartnerCapability,
  PartnerCandidateDto,
} from "../types";

interface PartnerWizardModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSuccess?: (business: BusinessDetailDto) => void;
  editBusiness?: BusinessDetailDto;
}

export function PartnerWizardModal({
  open,
  onOpenChange,
  onSuccess,
  editBusiness,
}: PartnerWizardModalProps) {
  const [step, setStep] = React.useState<1 | 2 | 3>(1);
  const [kind, setKind] = React.useState<BusinessKind>("HOTEL");
  const [displayName, setDisplayName] = React.useState("");
  const [description, setDescription] = React.useState("");
  const [selectedCapabilities, setSelectedCapabilities] = React.useState<PartnerCapability[]>([
    "HOTEL_LISTING",
    "HOTEL_INVENTORY",
    "HOTEL_BOOKING",
  ]);
  const [loading, setLoading] = React.useState(false);
  const [error, setError] = React.useState<string | null>(null);
  const errorAlertRef = React.useRef<HTMLDivElement>(null);

  // --- Place / Location Search state ---
  const [placeQuery, setPlaceQuery] = React.useState("");
  const { t } = useTranslation();
  const placeInputId = React.useId();
  const [placeResults, setPlaceResults] = React.useState<AutocompleteSuggestion[]>([]);
  const [placeError, setPlaceError] = React.useState<string | null>(null);
  const [searchAttempt, setSearchAttempt] = React.useState(0);
  const [selectedIndex, setSelectedIndex] = React.useState(-1);
  const [isResolvingPlace, setIsResolvingPlace] = React.useState(false);
  const searchRequest = React.useRef<AbortController | null>(null);
  const detailsRequest = React.useRef<AbortController | null>(null);
  const [isSearchingPlaces, setIsSearchingPlaces] = React.useState(false);
  const [selectedPlace, setSelectedPlace] = React.useState<Place | null>(null);
  const [customAddress, setCustomAddress] = React.useState("");
  const [selectedCity, setSelectedCity] = React.useState("");
  const [customCity, setCustomCity] = React.useState("");
  const [conflictCandidate, setConflictCandidate] = React.useState<PartnerCandidateDto | null>(null);
  const [isCheckingConflict, setIsCheckingConflict] = React.useState(false);

  // --- Proof of Ownership (Minh chứng quyền sở hữu cơ sở) ---
  const [taxCode, setTaxCode] = React.useState("");
  const [licenseNumber, setLicenseNumber] = React.useState("");
  const [legalRepresentative, setLegalRepresentative] = React.useState("");
  const [contactPhone, setContactPhone] = React.useState("");
  const [proofDocumentUrl, setProofDocumentUrl] = React.useState("");

  // --- Claim / Appeal Dispute Mode (Kháng cáo quyền quản lý cơ sở) ---
  const [isClaimMode, setIsClaimMode] = React.useState(false);
  const [claimSearchQuery, setClaimSearchQuery] = React.useState("");
  const [candidateResults, setCandidateResults] = React.useState<PartnerCandidateDto[]>([]);
  const [isSearchingCandidates, setIsSearchingCandidates] = React.useState(false);
  const [selectedCandidate, setSelectedCandidate] = React.useState<PartnerCandidateDto | null>(null);
  const [claimReason, setClaimReason] = React.useState("");
  const [claimSuccess, setClaimSuccess] = React.useState(false);
  const [submittingClaim, setSubmittingClaim] = React.useState(false);

  // Update default capabilities when kind changes
  React.useEffect(() => {
    if (kind === "HOTEL") {
      setSelectedCapabilities(["HOTEL_LISTING", "HOTEL_INVENTORY", "HOTEL_BOOKING"]);
    } else if (kind === "RESTAURANT") {
      setSelectedCapabilities(["RESTAURANT_LISTING", "RESTAURANT_MENU"]);
    } else if (kind === "RENTAL_SERVICE") {
      setSelectedCapabilities(["RENTAL_LISTING", "RENTAL_INVENTORY", "RENTAL_BOOKING"]);
    } else {
      setSelectedCapabilities(["GUIDE_LISTING", "GUIDE_PROMOTION", "GUIDE_INQUIRY"]);
    }
  }, [kind]);

  React.useEffect(() => {
    setIsResolvingPlace(false);
    return () => { detailsRequest.current?.abort(); };
  }, [open, kind, step, isClaimMode]);

  React.useEffect(() => {
    if (editBusiness) return;
    setSelectedPlace(null);
    setPlaceQuery("");
    setCustomAddress("");
  }, [kind, editBusiness]);

  React.useEffect(() => {
    if (!open || !editBusiness) return;
    const profile = editBusiness.draftProfile ?? {};
    setStep(2);
    setKind(editBusiness.kind);
    setDisplayName(editBusiness.displayName);
    setDescription(String(profile.bio ?? profile.description ?? ""));
    setCustomAddress(String(profile.address ?? ""));
    const existingDestination = String(profile.destination ?? "").trim();
    const knownDestination = POPULAR_DESTINATIONS.find(
      (destination) => destination.name.toLocaleLowerCase() === existingDestination.toLocaleLowerCase(),
    );
    setSelectedCity(knownDestination?.name ?? "");
    setCustomCity("");
    setTaxCode(String(profile.taxCode ?? ""));
    setLicenseNumber(String(profile.licenseNumber ?? ""));
    setLegalRepresentative(String(profile.legalRepresentative ?? ""));
    setContactPhone(String(profile.contactPhone ?? ""));
    setProofDocumentUrl(String(profile.proofDocumentUrl ?? ""));
    setSelectedCapabilities(editBusiness.capabilities ?? []);
    setError(null);
  }, [open, editBusiness]);

  React.useEffect(() => {
    const alert = errorAlertRef.current;
    if (error && typeof alert?.scrollIntoView === "function") {
      alert.scrollIntoView({ behavior: "smooth", block: "nearest" });
    }
  }, [error]);

  // Debounced autocomplete; abort guards also protect against stale responses.
  React.useEffect(() => {
    setPlaceResults([]);
    setPlaceError(null);
    setIsSearchingPlaces(false);
    if (!open || step !== 2 || isClaimMode || kind === "TOUR_GUIDE" ||
        selectedPlace || placeQuery.trim().length < 2) return;

    const controller = new AbortController();
    searchRequest.current = controller;
    setIsSearchingPlaces(true);
    const timer = setTimeout(async () => {
      try {
        const res = await getAutocomplete(placeQuery.trim(), undefined, undefined, 10, controller.signal);
        if (controller.signal.aborted) return;
        if (!res.success || !Array.isArray(res.data)) throw new Error();
        setPlaceResults(res.data.filter((item) => item.id && item.title));
      } catch (err) {
        if (!controller.signal.aborted) {
          setPlaceError(getSafeErrorMessage(err, t("partner.location.searchError")));
        }
      } finally {
        if (!controller.signal.aborted) setIsSearchingPlaces(false);
      }
    }, 300);

    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  }, [placeQuery, selectedPlace, open, step, kind, isClaimMode, searchAttempt, t]);

  // Use one guarded conflict check for both selected places and manual names.
  React.useEffect(() => {
    let active = true;
    const name = selectedPlace?.name || displayName.trim();
    setConflictCandidate(null);
    setIsCheckingConflict(false);
    // Editing an existing business must never be treated as a duplicate claim.
    if (!open || editBusiness || isClaimMode || isResolvingPlace || name.length < 3) return;

    const timer = setTimeout(async () => {
      setIsCheckingConflict(true);
      try {
        const candidates = await searchBusinessCandidates(kind, name);
        if (active) {
          setConflictCandidate(candidates?.find(
            (c) => c.displayName.toLowerCase() === name.toLowerCase(),
          ) || candidates?.[0] || null);
        }
      } catch {
        // Candidate lookup remains advisory; submission is validated server-side.
      } finally {
        if (active) setIsCheckingConflict(false);
      }
    }, 500);

    return () => { active = false; clearTimeout(timer); };
  }, [displayName, kind, selectedPlace, open, editBusiness, isClaimMode, isResolvingPlace]);

  // Debounced Business Candidate Search (for Claim / Appeal)
  React.useEffect(() => {
    if (!isClaimMode) return;
    if (!claimSearchQuery.trim() || claimSearchQuery.trim().length < 2) {
      setCandidateResults([]);
      setIsSearchingCandidates(false);
      return;
    }

    const timer = setTimeout(async () => {
      try {
        setIsSearchingCandidates(true);
        const res = await searchBusinessCandidates(kind, claimSearchQuery.trim());
        setCandidateResults(res || []);
      } catch {
        setCandidateResults([]);
      } finally {
        setIsSearchingCandidates(false);
      }
    }, 350);

    return () => clearTimeout(timer);
  }, [claimSearchQuery, isClaimMode, kind]);

  const resetForm = () => {
    searchRequest.current?.abort();
    detailsRequest.current?.abort();
    setIsResolvingPlace(false);
    setPlaceError(null);
    setStep(1);
    setDisplayName("");
    setDescription("");
    setError(null);
    setPlaceQuery("");
    setPlaceResults([]);
    setSelectedPlace(null);
    setConflictCandidate(null);
    setIsCheckingConflict(false);
    setCustomAddress("");
    setSelectedCity("");
    setCustomCity("");
    setTaxCode("");
    setLicenseNumber("");
    setLegalRepresentative("");
    setContactPhone("");
    setProofDocumentUrl("");
    setIsClaimMode(false);
    setClaimSearchQuery("");
    setCandidateResults([]);
    setSelectedCandidate(null);
    setClaimReason("");
    setClaimSuccess(false);
    setSubmittingClaim(false);
  };

  const handleCapabilityToggle = (cap: PartnerCapability) => {
    setSelectedCapabilities((prev) =>
      prev.includes(cap) ? prev.filter((c) => c !== cap) : [...prev, cap],
    );
  };

  const changePlaceQuery = (query: string) => {
    searchRequest.current?.abort();
    detailsRequest.current?.abort();
    setIsResolvingPlace(false);
    setIsSearchingPlaces(false);
    setPlaceError(null);
    setPlaceResults([]);
    setSelectedIndex(-1);
    setPlaceQuery(query);
  };

  const handleKeyDown = (e: React.KeyboardEvent<HTMLInputElement>) => {
    if (placeResults.length === 0) return;

    if (e.key === "ArrowDown") {
      e.preventDefault();
      setSelectedIndex((prev) => (prev < placeResults.length - 1 ? prev + 1 : 0));
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setSelectedIndex((prev) => (prev > 0 ? prev - 1 : placeResults.length - 1));
    } else if (e.key === "Enter") {
      e.preventDefault();
      if (selectedIndex >= 0 && selectedIndex < placeResults.length) {
        void handleSelectPlace(placeResults[selectedIndex]);
      }
    } else if (e.key === "Escape") {
      setPlaceResults([]);
      setSelectedIndex(-1);
    }
  };

  const handleSelectPlace = async (suggestion: AutocompleteSuggestion) => {
    searchRequest.current?.abort();
    detailsRequest.current?.abort();
    setSelectedIndex(-1);
    const controller = new AbortController();
    detailsRequest.current = controller;
    setIsSearchingPlaces(false);
    setIsResolvingPlace(true);
    setPlaceError(null);
    try {
      const res = await getPlaceDetails(suggestion.id, undefined, undefined, undefined, controller.signal);
      if (controller.signal.aborted) return;
      const place = res.data;
      if (!res.success || !place?.id || !place.name || !place.location ||
          !Number.isFinite(place.location.lat) || !Number.isFinite(place.location.lng) ||
          Math.abs(place.location.lat) > 90 || Math.abs(place.location.lng) > 180 ||
          (place.id !== suggestion.id && place.providerPlaceId !== suggestion.id)) {
        throw new Error();
      }
      setSelectedPlace(place);
      if (!editBusiness) setDisplayName(place.name);
      setCustomAddress(place.address || suggestion.subtitle || "");
      const matchedCity = (place.city || "").trim();
      if (matchedCity) {
        const knownDestination = POPULAR_DESTINATIONS.find(
          (dest) => dest.name.toLocaleLowerCase() === matchedCity.toLocaleLowerCase(),
        );
        if (knownDestination) {
          setSelectedCity(knownDestination.name);
          setCustomCity("");
        } else {
          setSelectedCity("__custom__");
          setCustomCity(matchedCity);
        }
      }
      setPlaceQuery("");
      setPlaceResults([]);
    } catch (err) {
      if (!controller.signal.aborted) {
        setPlaceError(getSafeErrorMessage(err, t("partner.location.detailsError")));
      }
    } finally {
      if (!controller.signal.aborted) setIsResolvingPlace(false);
    }
  };

  const handleSubmit = async () => {
    if (isResolvingPlace) return;
    if (!displayName.trim()) {
      setError(t("partner.wizard.displayNameRequired"));
      return;
    }

    const destination = (selectedCity === "__custom__" ? customCity.trim() : selectedCity.trim())
      || selectedPlace?.city?.trim()
      || "";
    const isPlaceBusiness = kind === "HOTEL" || kind === "RESTAURANT" || kind === "RENTAL_SERVICE";
    if (isPlaceBusiness && (!destination || !customAddress.trim())) {
      setError(t("partner.profileUpdate.citySelectionRequired"));
      return;
    }
    if (isPlaceBusiness && (!editBusiness || placeQuery.trim()) && !selectedPlace) {
      setError(t("partner.profileUpdate.locationSelectionRequired"));
      return;
    }

    try {
      setLoading(true);
      setError(null);

      const originalProfile = editBusiness?.draftProfile ?? {};
      const nextDestination = destination;
      const nextAddress = customAddress.trim();
      const locationChanged = isPlaceBusiness && (
        String(originalProfile.destination ?? "") !== nextDestination ||
        String(originalProfile.address ?? "") !== nextAddress
      );
      const draftProfile: Record<string, unknown> = {
        ...originalProfile,
        bio: description.trim(),
        description: description.trim(),
        ...(isPlaceBusiness ? {
          destination: nextDestination,
          address: nextAddress,
          ...(selectedPlace ? {
            placeId: selectedPlace.id || selectedPlace.providerPlaceId,
            placeName: selectedPlace.name,
            lat: selectedPlace.location?.lat,
            lng: selectedPlace.location?.lng,
          } : locationChanged ? { placeId: null, placeName: null, lat: null, lng: null } : {}),
        } : {}),
        taxCode: taxCode.trim(),
        licenseNumber: licenseNumber.trim(),
        legalRepresentative: legalRepresentative.trim(),
        contactPhone: contactPhone.trim(),
        proofDocumentUrl: proofDocumentUrl.trim(),
      };

      if (editBusiness) {
        const hasChanges =
          displayName.trim() !== editBusiness.displayName ||
          Object.entries(draftProfile).some(([key, value]) => {
            const current = editBusiness.draftProfile?.[key];
            const normalize = (entry: unknown) => entry == null || entry === "" ? null : entry;
            return JSON.stringify(normalize(value)) !== JSON.stringify(normalize(current));
          });
        if (!hasChanges) {
          setError(t("partner.profileUpdate.noChanges"));
          return;
        }
        const updatedDraft = await updateBusinessDraft(editBusiness.id, {
          expectedVersion: editBusiness.version,
          displayName: displayName.trim(),
          draftProfile,
        });

        let currentBusiness = updatedDraft;
        if (!editBusiness.requiresReverification) {
          currentBusiness = await declareBusinessMaterialChange(editBusiness.id, {
            expectedVersion: updatedDraft.version,
            kind: locationChanged ? "LOCATION" : "REPRESENTATION",
            reason: locationChanged
              ? t("partner.profileUpdate.locationChangeReason")
              : t("partner.profileUpdate.profileChangeReason"),
          });
        }

        const applications = await getBusinessApplications(editBusiness.id);
        const approvedApplication = applications.find((application) => application.id === editBusiness.approvedRevisionId);
        const requestedCapabilities = editBusiness.capabilities?.length
          ? editBusiness.capabilities
          : kind === "HOTEL"
            ? ["HOTEL_LISTING", "HOTEL_INVENTORY", "HOTEL_BOOKING"] as PartnerCapability[]
            : kind === "RESTAURANT"
              ? ["RESTAURANT_LISTING", "RESTAURANT_MENU"] as PartnerCapability[]
              : kind === "RENTAL_SERVICE"
                ? ["RENTAL_LISTING", "RENTAL_INVENTORY", "RENTAL_BOOKING"] as PartnerCapability[]
                : ["GUIDE_LISTING", "GUIDE_PROMOTION", "GUIDE_INQUIRY"] as PartnerCapability[];

        await submitBusinessApplication(editBusiness.id, {
          expectedVersion: currentBusiness.version,
          requestedCapabilities,
          checklistId: `CHK-${kind === "TOUR_GUIDE" ? "GUIDE" : kind === "RENTAL_SERVICE" ? "RENTAL" : kind}-V1`,
          checklistVersion: "1.0",
          profileSnapshot: { ...draftProfile, displayName: displayName.trim() },
          ...(approvedApplication?.documentIds?.length ? { documentIds: approvedApplication.documentIds } : {}),
        });
        onSuccess?.(currentBusiness);
        onOpenChange(false);
        resetForm();
        return;
      }

      // 1. Create Business Draft
      const draft = await createBusinessDraft({
        kind,
        displayName: displayName.trim(),
        draftProfile,
      });

      // 2. Submit Application for Admin Approval
      await submitBusinessApplication(draft.id, {
        expectedVersion: draft.version,
        requestedCapabilities: selectedCapabilities,
        checklistId: `CHK-${kind === "TOUR_GUIDE" ? "GUIDE" : kind === "RENTAL_SERVICE" ? "RENTAL" : kind}-V1`,
        checklistVersion: "1.0",
        profileSnapshot: {
          ...draftProfile,
          displayName: displayName.trim(),
        },
      });

      onSuccess?.(draft);
      onOpenChange(false);
      resetForm();
    } catch (err: unknown) {
      setError(getSafeErrorMessage(err, t("partner.profileUpdate.submitFailed")));
    } finally {
      setLoading(false);
    }
  };

  const handleClaimSubmit = async () => {
    if (!selectedCandidate) {
      setError(t("partner.wizard.claimSelectBusinessRequired"));
      return;
    }
    if (!claimReason.trim() || claimReason.trim().length < 10) {
      setError(t("partner.wizard.claimReasonMinLength"));
      return;
    }

    try {
      setSubmittingClaim(true);
      setError(null);

      const claimDetails = [
        claimReason.trim(),
        taxCode.trim() ? t("partner.wizard.claimDetailTaxCode", { value: taxCode.trim() }) : "",
        licenseNumber.trim() ? t("partner.wizard.claimDetailLicense", { value: licenseNumber.trim() }) : "",
        legalRepresentative.trim() ? t("partner.wizard.claimDetailRepresentative", { value: legalRepresentative.trim() }) : "",
        contactPhone.trim() ? t("partner.wizard.claimDetailPhone", { value: contactPhone.trim() }) : "",
        proofDocumentUrl.trim() ? t("partner.wizard.claimDetailProof", { value: proofDocumentUrl.trim() }) : "",
      ]
        .filter(Boolean)
        .join(" | ");

      await createManagementClaim({
        businessId: selectedCandidate.id,
        reason: claimDetails,
      });

      setClaimSuccess(true);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : t("partner.wizard.claimSubmitFailed"));
    } finally {
      setSubmittingClaim(false);
    }
  };

  return (
    <Dialog
      open={open}
      onOpenChange={(val) => {
        onOpenChange(val);
        if (!val) resetForm();
      }}
    >
      <DialogContent className="sm:max-w-xl max-h-[90vh] overflow-y-auto">
        <DialogHeader>
          <div className="flex items-center justify-between">
            <DialogTitle className="text-xl font-bold">
              {isClaimMode
                ? t("partner.wizard.claimTitle")
                : step === 1
                  ? t("partner.wizard.step1Title")
                  : step === 2
                    ? editBusiness ? t("partner.profileUpdate.title") : t("partner.wizard.step2Title")
                    : t("partner.wizard.step3Title")}
            </DialogTitle>
          </div>
          <DialogDescription>
            {isClaimMode
              ? t("partner.wizard.claimDescription")
              : step === 1
                ? t("partner.wizard.step1Description")
                : step === 2
                    ? editBusiness ? t("partner.profileUpdate.description") : t("partner.wizard.step2Description")
                  : t("partner.wizard.step3Description")}
          </DialogDescription>
        </DialogHeader>

        {error && (
          <div ref={errorAlertRef} role="alert" className="flex items-start gap-2 rounded-md bg-destructive/10 p-3 text-xs text-destructive">
            <AlertCircle className="h-4 w-4 shrink-0 mt-0.5" />
            <span className="flex-1">{error}</span>
          </div>
        )}

        {/* ------------------------------------------------------------- */}
        {/* CLAIM / APPEAL MODE (Kháng cáo quyền quản lý)                   */}
        {/* ------------------------------------------------------------- */}
        {isClaimMode ? (
          <div className="space-y-4 py-2">
            {claimSuccess ? (
              <div className="rounded-xl border border-emerald-500/20 bg-emerald-500/10 p-6 text-center space-y-3">
                <CheckCircle2 className="h-10 w-10 text-emerald-600 mx-auto" />
                <h3 className="font-semibold text-foreground text-sm">
                  {t("partner.wizard.claimSuccessTitle")}
                </h3>
                <p className="text-xs text-muted-foreground leading-relaxed">
                  {t("partner.wizard.claimSuccessDesc")}
                </p>
                <Button
                  size="sm"
                  className="mt-2"
                  onClick={() => {
                    resetForm();
                    onOpenChange(false);
                  }}
                >
                  {t("partner.wizard.done")}
                </Button>
              </div>
            ) : (
              <>
                <div className="rounded-lg border border-amber-500/30 bg-amber-500/10 p-3 text-xs text-amber-700 dark:text-amber-300 flex items-start gap-2">
                  <ShieldAlert className="h-4 w-4 shrink-0 mt-0.5" />
                  <div className="space-y-1">
                    <p className="font-semibold">{t("partner.wizard.claimNoticeTitle")}</p>
                    <p className="text-[11px] leading-relaxed">
                      {t("partner.wizard.claimNoticeDesc")}
                    </p>
                  </div>
                </div>

                {/* Target Business Lookup */}
                <div className="space-y-1.5">
                  <label className="text-xs font-semibold text-foreground block">
                    {t("partner.wizard.claimSearchLabel")}
                  </label>
                  <div className="relative">
                    <Search className="absolute left-3 top-2.5 h-4 w-4 text-muted-foreground" />
                    <Input
                      placeholder={t("partner.wizard.claimSearchPlaceholder")}
                      value={claimSearchQuery}
                      onChange={(e) => setClaimSearchQuery(e.target.value)}
                      className="pl-9 text-xs"
                    />
                  </div>

                  {isSearchingCandidates && (
                    <p className="text-[11px] text-muted-foreground mt-1">{t("partner.wizard.claimSearching")}</p>
                  )}

                  {candidateResults.length > 0 && !selectedCandidate && (
                    <div className="rounded-lg border border-border bg-card shadow-sm max-h-48 overflow-y-auto divide-y divide-border/60">
                      {candidateResults.map((cand) => (
                        <div
                          key={cand.id}
                          onClick={() => {
                            setSelectedCandidate(cand);
                            setCandidateResults([]);
                            setClaimSearchQuery(cand.displayName);
                          }}
                          className="p-2.5 hover:bg-muted/50 cursor-pointer text-xs transition-colors"
                        >
                          <div className="flex items-center justify-between">
                            <span className="font-medium text-foreground">{cand.displayName}</span>
                            <Badge variant="outline" className="text-micro">
                              {t(`admin.partners.kinds.${cand.kind}`)}
                            </Badge>
                          </div>
                          {cand.address && (
                            <p className="text-[11px] text-muted-foreground mt-0.5">{cand.address}</p>
                          )}
                        </div>
                      ))}
                    </div>
                  )}

                  {selectedCandidate && (
                    <div className="flex items-center justify-between rounded-lg border border-primary/30 bg-primary/5 p-2.5 text-xs mt-2">
                      <div>
                        <span className="font-semibold text-foreground block">
                          {selectedCandidate.displayName}
                        </span>
                        {(selectedCandidate.address || selectedCandidate.destination) && (
                          <span className="text-[11px] text-muted-foreground block truncate">
                            {selectedCandidate.address || selectedCandidate.destination}
                          </span>
                        )}
                      </div>
                      <Button
                        type="button"
                        variant="ghost"
                        size="sm"
                        aria-label={t("common.clear")}
                        onClick={() => setSelectedCandidate(null)}
                      >
                        <X className="h-3.5 w-3.5" />
                      </Button>
                    </div>
                  )}
                </div>

                {/* Evidence & Argument Fields */}
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1">
                  <div>
                    <label className="text-xs font-medium text-foreground block mb-1">
                      {t("partner.wizard.claimTaxCodeLabel")}
                    </label>
                    <Input
                      placeholder={t("partner.wizard.claimTaxCodePlaceholder")}
                      value={taxCode}
                      onChange={(e) => setTaxCode(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                  <div>
                    <label className="text-xs font-medium text-foreground block mb-1">
                      {t("partner.wizard.claimLicenseLabel")}
                    </label>
                    <Input
                      placeholder={t("partner.wizard.claimLicensePlaceholder")}
                      value={licenseNumber}
                      onChange={(e) => setLicenseNumber(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  <div>
                    <label className="text-xs font-medium text-foreground block mb-1">
                      {t("partner.wizard.claimRepLabel")}
                    </label>
                    <Input
                      placeholder={t("partner.wizard.ownerNamePlaceholder")}
                      value={legalRepresentative}
                      onChange={(e) => setLegalRepresentative(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                  <div>
                    <label className="text-xs font-medium text-foreground block mb-1">
                      {t("partner.wizard.claimPhoneLabel")}
                    </label>
                    <Input
                      placeholder={t("partner.wizard.claimPhonePlaceholder")}
                      value={contactPhone}
                      onChange={(e) => setContactPhone(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                </div>

                <div>
                  <label className="text-xs font-medium text-foreground block mb-1">
                    {t("partner.wizard.claimProofLabel")}
                  </label>
                  <Input
                    placeholder="https://drive.google.com/..."
                    value={proofDocumentUrl}
                    onChange={(e) => setProofDocumentUrl(e.target.value)}
                    className="text-xs"
                  />
                </div>

                <div>
                  <label className="text-xs font-semibold text-foreground block mb-1">
                    {t("partner.wizard.claimReasonLabel")}
                  </label>
                  <Textarea
                    rows={3}
                    placeholder={t("partner.wizard.claimReasonPlaceholder")}
                    value={claimReason}
                    onChange={(e) => setClaimReason(e.target.value)}
                    className="text-xs"
                  />
                </div>

                <div className="flex items-center justify-between pt-3 border-t border-border/60">
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={() => setIsClaimMode(false)}
                    disabled={submittingClaim}
                  >
                    <ArrowLeft className="mr-1.5 h-3.5 w-3.5" /> {t("partner.wizard.backToCreate")}
                  </Button>

                  <Button
                    type="button"
                    size="sm"
                    className="bg-amber-600 hover:bg-amber-700 text-white"
                    onClick={handleClaimSubmit}
                    disabled={submittingClaim || !selectedCandidate}
                  >
                    {submittingClaim ? t("partner.wizard.submittingClaim") : t("partner.wizard.submitClaim")}
                  </Button>
                </div>
              </>
            )}
          </div>
        ) : (
          /* ------------------------------------------------------------- */
          /* STANDARD ONBOARDING WIZARD                                    */
          /* ------------------------------------------------------------- */
          <>
            {/* Step 1: Select Kind */}
            {!editBusiness && step === 1 && (
              <div className="grid grid-cols-1 gap-3 py-3">
                <button
                  type="button"
                  onClick={() => setKind("HOTEL")}
                  className={`flex items-start gap-4 rounded-xl border p-4 text-left transition-all ${
                    kind === "HOTEL"
                      ? "border-primary bg-primary/5 ring-2 ring-primary/20"
                      : "border-border hover:border-primary/40 bg-card"
                  }`}
                >
                  <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-blue-500/10 text-blue-600 dark:text-blue-400">
                    <Building2 className="h-6 w-6" />
                  </div>
                  <div className="flex-1">
                    <p className="font-semibold text-foreground text-sm">{t("partner.wizard.kindHotelTitle")}</p>
                    <p className="text-xs text-muted-foreground mt-0.5">
                      {t("partner.wizard.kindHotelDesc")}
                    </p>
                  </div>
                  {kind === "HOTEL" && <Check className="h-5 w-5 text-primary" />}
                </button>

                <button
                  type="button"
                  onClick={() => setKind("RESTAURANT")}
                  className={`flex items-start gap-4 rounded-xl border p-4 text-left transition-all ${
                    kind === "RESTAURANT"
                      ? "border-primary bg-primary/5 ring-2 ring-primary/20"
                      : "border-border hover:border-primary/40 bg-card"
                  }`}
                >
                  <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-amber-500/10 text-amber-600 dark:text-amber-400">
                    <Utensils className="h-6 w-6" />
                  </div>
                  <div className="flex-1">
                    <p className="font-semibold text-foreground text-sm">{t("partner.wizard.kindRestaurantTitle")}</p>
                    <p className="text-xs text-muted-foreground mt-0.5">
                      {t("partner.wizard.kindRestaurantDesc")}
                    </p>
                  </div>
                  {kind === "RESTAURANT" && <Check className="h-5 w-5 text-primary" />}
                </button>

                <button
                  type="button"
                  onClick={() => setKind("RENTAL_SERVICE")}
                  className={`flex items-start gap-4 rounded-xl border p-4 text-left transition-all ${
                    kind === "RENTAL_SERVICE"
                      ? "border-primary bg-primary/5 ring-2 ring-primary/20"
                      : "border-border hover:border-primary/40 bg-card"
                  }`}
                >
                  <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-lg bg-teal-500/10 text-teal-600 dark:text-teal-400">
                    <Car className="h-6 w-6" />
                  </div>
                  <div className="flex-1">
                    <p className="font-semibold text-foreground text-sm">{t("partner.wizard.kindRentalTitle")}</p>
                    <p className="text-xs text-muted-foreground mt-0.5">
                      {t("partner.wizard.kindRentalDesc")}
                    </p>
                  </div>
                  {kind === "RENTAL_SERVICE" && <Check className="h-5 w-5 text-primary" />}
                </button>
              </div>
            )}

            {/* Step 2: Information & Location Verification */}
            {step === 2 && (
              <div className="space-y-4 py-3">
                {/* Location Search for HOTEL / RESTAURANT / RENTAL_SERVICE */}
                {(kind === "HOTEL" || kind === "RESTAURANT" || kind === "RENTAL_SERVICE") && (
                  <div className="space-y-2.5 p-3.5 rounded-xl border border-border/80 bg-muted/20">
                    <div className="flex items-center justify-between">
                      <label htmlFor={placeInputId} className="text-xs font-semibold text-foreground flex items-center gap-1.5">
                        <MapPin className="h-3.5 w-3.5 text-primary" /> {t("partner.location.label")}
                      </label>
                      {selectedPlace && (
                        <span className="text-[11px] text-emerald-600 dark:text-emerald-400 font-medium flex items-center gap-1">
                          <Check className="h-3 w-3" /> {t("partner.location.matched")}
                        </span>
                      )}
                    </div>

                    {!selectedPlace ? (
                      <div className="relative">
                        <Search className="absolute left-3 top-2.5 h-4 w-4 text-muted-foreground" />
                        <Input
                          id={placeInputId}
                          maxLength={200}
                          autoComplete="off"
                          placeholder={
                            kind === "HOTEL"
                              ? t("partner.location.hotelPlaceholder")
                              : kind === "RESTAURANT"
                              ? t("partner.location.restaurantPlaceholder")
                              : t("partner.wizard.rentalLocationPlaceholder")
                          }
                          value={placeQuery}
                          onChange={(e) => changePlaceQuery(e.target.value)}
                          onKeyDown={handleKeyDown}
                          className="pl-9 pr-14 text-xs"
                        />
                        {(isSearchingPlaces || isResolvingPlace) && (
                          <Loader2 className="absolute right-8 top-2.5 h-4 w-4 text-muted-foreground animate-spin shrink-0" />
                        )}
                        {placeQuery && (
                          <button
                            type="button"
                            aria-label={t("common.clear")}
                            onClick={() => changePlaceQuery("")}
                            className="absolute right-2.5 top-2.5 text-muted-foreground hover:text-foreground cursor-pointer"
                          >
                            <X className="h-3.5 w-3.5" />
                          </button>
                        )}
                      </div>
                    ) : (
                      /* Selected Place Badge */
                      <div className="flex items-center justify-between rounded-lg border border-emerald-500/30 bg-emerald-500/5 p-2.5 text-xs">
                        <div className="space-y-0.5 min-w-0 pr-2">
                          <span className="font-semibold text-foreground block truncate">
                            {selectedPlace.name}
                          </span>
                          <span className="text-[11px] text-muted-foreground block truncate">
                            {selectedPlace.address ||
                              (selectedPlace.location
                                ? t("partner.location.coordinates", { lat: selectedPlace.location.lat.toFixed(5), lng: selectedPlace.location.lng.toFixed(5) })
                                : "")}
                          </span>
                        </div>
                        <Button
                          type="button"
                          variant="ghost"
                          size="sm"
                          aria-label={t("common.clear")}
                          onClick={() => {
                            setSelectedPlace(null);
                            setConflictCandidate(null);
                            changePlaceQuery("");
                          }}
                          className="h-7 w-7 p-0 text-muted-foreground hover:text-foreground shrink-0 cursor-pointer"
                        >
                          <X className="h-3.5 w-3.5" />
                        </Button>
                      </div>
                    )}

                    {isResolvingPlace && (
                      <p role="status" className="text-[11px] text-muted-foreground flex items-center gap-1.5 animate-pulse">
                        <Loader2 className="h-3 w-3 animate-spin text-primary" />
                        {t("partner.location.resolving")}
                      </p>
                    )}
                    {placeError && (
                      <div role="alert" className="text-xs text-destructive">
                        {placeError}
                        {!placeResults.length && (
                          <Button type="button" variant="ghost" size="sm" onClick={() => setSearchAttempt((n) => n + 1)}>
                            {t("common.retry")}
                          </Button>
                        )}
                      </div>
                    )}
                    {!selectedPlace && placeQuery.trim().length >= 2 && !isSearchingPlaces && !isResolvingPlace && !placeError && !placeResults.length && (
                      <p role="status" className="text-xs text-muted-foreground">{t("partner.location.empty")}</p>
                    )}

                    {isCheckingConflict && (
                      <p className="text-[11px] text-muted-foreground flex items-center gap-1.5 animate-pulse">
                        {t("partner.location.checkingConflict")}
                      </p>
                    )}

                    {/* Place Dropdown suggestions (aligned with search-bar on dev) */}
                    {placeResults.length > 0 && !selectedPlace && (
                      <div className="rounded-xl border border-border bg-card p-1.5 shadow-lg max-h-52 overflow-y-auto backdrop-blur-md animate-in fade-in-0 zoom-in-95">
                        <div className="text-micro font-semibold text-muted-foreground uppercase tracking-wider px-3 py-1.5">
                          {t("places.suggestionsTitle")}
                        </div>
                        <ul className="space-y-0.5">
                          {placeResults.map((p, index) => (
                            <li
                              key={p.id || index}
                              onClick={() => void handleSelectPlace(p)}
                              className={cn(
                                "flex items-center gap-2.5 px-3 py-2 text-xs rounded-lg cursor-pointer transition-colors",
                                selectedIndex === index
                                  ? "bg-accent text-accent-foreground font-medium"
                                  : "hover:bg-muted text-foreground"
                              )}
                            >
                              <MapPin className="h-4 w-4 text-primary shrink-0" />
                              <div className="flex flex-col overflow-hidden">
                                <span className="truncate font-medium">{p.title}</span>
                                {p.subtitle && (
                                  <span className="truncate text-[11px] text-muted-foreground">
                                    {p.subtitle}
                                  </span>
                                )}
                              </div>
                            </li>
                          ))}
                        </ul>
                      </div>
                    )}

                    {/* Conflict / Appeal Notice: ONLY when another partner already claimed this place */}
                    {!editBusiness && conflictCandidate && (
                      <div className="rounded-xl border border-amber-500/40 bg-amber-500/10 p-3 text-xs space-y-2 animate-in fade-in-50">
                        <div className="flex items-start gap-2.5">
                          <ShieldAlert className="h-4 w-4 text-amber-600 dark:text-amber-400 shrink-0 mt-0.5" />
                          <div className="flex-1 space-y-1">
                            <p className="font-semibold text-foreground">
                              {t("partner.wizard.conflictTitle")}
                            </p>
                            <p className="text-[11px] text-muted-foreground leading-relaxed">
                              {t("partner.wizard.conflictDesc", { name: conflictCandidate.displayName })}
                            </p>
                          </div>
                        </div>
                        <div className="flex justify-end pt-1">
                          <Button
                            type="button"
                            size="sm"
                            variant="outline"
                            onClick={() => {
                              setSelectedCandidate(conflictCandidate);
                              setClaimSearchQuery(conflictCandidate.displayName);
                              setIsClaimMode(true);
                            }}
                            className="h-8 text-xs border-amber-500/40 bg-card hover:bg-amber-500/10 text-amber-700 dark:text-amber-300 font-medium shadow-xs"
                          >
                            <ShieldAlert className="h-3.5 w-3.5 mr-1.5 text-amber-500" />
                            {t("partner.wizard.fileClaimButton")}
                          </Button>
                        </div>
                      </div>
                    )}
                  </div>
                )}

                {/* Display Name */}
                <div>
                  <label className="text-xs font-semibold text-foreground mb-1 block">
                    {kind === "TOUR_GUIDE"
                      ? t("partner.wizard.guideDisplayNameLabel")
                      : t("partner.wizard.businessDisplayNameLabel")}
                  </label>
                  <Input
                    placeholder={
                      kind === "RENTAL_SERVICE"
                        ? t("partner.wizard.rentalNamePlaceholder")
                        : kind === "HOTEL"
                        ? t("partner.wizard.hotelNamePlaceholder")
                        : kind === "RESTAURANT"
                        ? t("partner.wizard.restaurantNamePlaceholder")
                        : t("partner.wizard.guideNamePlaceholder")
                    }
                    value={displayName}
                    disabled={isResolvingPlace}
                    onChange={(e) => setDisplayName(e.target.value)}
                    className="text-xs"
                  />
                </div>

                {/* Custom Address (if hotel/restaurant/rental) */}
                {(kind === "HOTEL" || kind === "RESTAURANT" || kind === "RENTAL_SERVICE") && (
                  <>
                  <div>
                    <label className="text-xs font-medium text-foreground mb-1 block">
                      {t("partner.profileUpdate.destination")}
                    </label>
                    <select
                      value={selectedCity}
                      onChange={(event) => setSelectedCity(event.target.value)}
                      required
                      aria-label={t("partner.profileUpdate.destination")}
                      className="flex h-10 w-full rounded-xl border border-input bg-background px-3.5 py-2 text-control shadow-2xs transition-all focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1"
                    >
                      <option value="">{t("partner.profileUpdate.selectCity")}</option>
                      {POPULAR_DESTINATIONS.map((destination) => (
                        <option key={destination.id} value={destination.name}>
                          {destination.name}
                        </option>
                      ))}
                      <option value="__custom__">{t("partner.profileUpdate.customCity")}</option>
                    </select>
                    {selectedCity === "__custom__" && (
                      <Input
                        value={customCity}
                        onChange={(event) => setCustomCity(event.target.value)}
                        maxLength={120}
                        placeholder={t("partner.profileUpdate.customCityPlaceholder")}
                        className="mt-2 text-xs"
                        required
                      />
                    )}
                    <p className="mt-1 text-[11px] text-muted-foreground">{t("partner.profileUpdate.selectCityHint")}</p>
                  </div>
                  <div className="mt-3">
                    <label className="text-xs font-medium text-foreground mb-1 block">
                      {t("partner.wizard.detailedAddressLabel")}
                    </label>
                    <Input
                      placeholder={t("partner.wizard.detailedAddressPlaceholder")}
                      value={customAddress}
                      disabled={isResolvingPlace}
                      onChange={(e) => setCustomAddress(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                  </>
                )}

                {/* Legal & Ownership Proof / Professional Verification */}
                <div className="space-y-3 pt-2 border-t border-border/60">
                  <span className="text-xs font-semibold text-foreground flex items-center gap-1.5">
                    <FileText className="h-3.5 w-3.5 text-primary" />
                    {kind === "TOUR_GUIDE"
                      ? t("partner.wizard.legalGuideTitle")
                      : kind === "RENTAL_SERVICE"
                      ? t("partner.wizard.legalRentalTitle")
                      : t("partner.wizard.legalBusinessTitle")}
                  </span>

                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label className="text-[11px] font-medium text-muted-foreground block mb-1">
                        {kind === "TOUR_GUIDE"
                          ? t("partner.wizard.personalTaxCodeLabel")
                          : t("partner.wizard.businessTaxCodeLabel")}
                      </label>
                      <Input
                        placeholder={t("partner.wizard.taxCodePlaceholder")}
                        value={taxCode}
                        onChange={(e) => setTaxCode(e.target.value)}
                        className="text-xs"
                      />
                    </div>
                    <div>
                      <label className="text-[11px] font-medium text-muted-foreground block mb-1">
                        {kind === "TOUR_GUIDE"
                          ? t("partner.wizard.guideCardNumberLabel")
                          : t("partner.wizard.businessLicenseNumberLabel")}
                      </label>
                      <Input
                        placeholder={
                          kind === "TOUR_GUIDE"
                            ? t("partner.wizard.guideCardNumberPlaceholder")
                            : t("partner.wizard.businessLicenseNumberPlaceholder")
                        }
                        value={licenseNumber}
                        onChange={(e) => setLicenseNumber(e.target.value)}
                        className="text-xs"
                      />
                    </div>
                  </div>

                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label className="text-[11px] font-medium text-muted-foreground block mb-1">
                        {kind === "TOUR_GUIDE"
                          ? t("partner.wizard.guideFullNameLabel")
                          : t("partner.wizard.legalRepLabel")}
                      </label>
                      <Input
                        placeholder={
                          kind === "TOUR_GUIDE"
                            ? t("partner.wizard.fullNamePlaceholder")
                            : t("partner.wizard.ownerNamePlaceholder")
                        }
                        value={legalRepresentative}
                        onChange={(e) => setLegalRepresentative(e.target.value)}
                        className="text-xs"
                      />
                    </div>
                    <div>
                      <label className="text-[11px] font-medium text-muted-foreground block mb-1">
                        {t("partner.wizard.verifyPhoneLabel")}
                      </label>
                      <Input
                        placeholder={t("partner.wizard.phonePlaceholder")}
                        value={contactPhone}
                        onChange={(e) => setContactPhone(e.target.value)}
                        className="text-xs"
                      />
                    </div>
                  </div>

                  <div>
                    <label className="text-[11px] font-medium text-muted-foreground block mb-1">
                      {kind === "TOUR_GUIDE"
                        ? t("partner.wizard.guideProofLabel")
                        : kind === "RENTAL_SERVICE"
                        ? t("partner.wizard.rentalProofLabel")
                        : t("partner.wizard.businessProofLabel")}
                    </label>
                    <Input
                      placeholder="https://drive.google.com/file/d/..."
                      value={proofDocumentUrl}
                      onChange={(e) => setProofDocumentUrl(e.target.value)}
                      className="text-xs"
                    />
                  </div>
                </div>

                {/* Description / Bio */}
                <div>
                  <label className="text-xs font-semibold text-foreground mb-1 block">
                    {t("partner.wizard.bioLabel")}
                  </label>
                  <Textarea
                    rows={3}
                    placeholder={t("partner.wizard.bioPlaceholder")}
                    value={description}
                    onChange={(e) => setDescription(e.target.value)}
                    className="text-xs"
                  />
                </div>
              </div>
            )}

            {/* Step 3: Capabilities */}
            {!editBusiness && step === 3 && (
              <div className="space-y-3 py-3">
                <p className="text-xs text-muted-foreground mb-2">
                  {t("partner.wizard.capabilitiesNote")}
                </p>

                {kind === "TOUR_GUIDE" && (
                  <>
                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("GUIDE_LISTING")}
                        onChange={() => handleCapabilityToggle("GUIDE_LISTING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capGuideListingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capGuideListingDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("GUIDE_PROMOTION")}
                        onChange={() => handleCapabilityToggle("GUIDE_PROMOTION")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capGuidePromotionTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capGuidePromotionDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("GUIDE_INQUIRY")}
                        onChange={() => handleCapabilityToggle("GUIDE_INQUIRY")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capGuideInquiryTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capGuideInquiryDesc")}
                        </span>
                      </div>
                    </label>
                  </>
                )}

                {kind === "HOTEL" && (
                  <>
                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("HOTEL_LISTING")}
                        onChange={() => handleCapabilityToggle("HOTEL_LISTING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capHotelListingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capHotelListingDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("HOTEL_INVENTORY")}
                        onChange={() => handleCapabilityToggle("HOTEL_INVENTORY")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capHotelInventoryTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capHotelInventoryDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("HOTEL_BOOKING")}
                        onChange={() => handleCapabilityToggle("HOTEL_BOOKING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capHotelBookingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capHotelBookingDesc")}
                        </span>
                      </div>
                    </label>
                  </>
                )}

                {kind === "RESTAURANT" && (
                  <>
                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("RESTAURANT_LISTING")}
                        onChange={() => handleCapabilityToggle("RESTAURANT_LISTING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capRestaurantListingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capRestaurantListingDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("RESTAURANT_MENU")}
                        onChange={() => handleCapabilityToggle("RESTAURANT_MENU")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capRestaurantMenuTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capRestaurantMenuDesc")}
                        </span>
                      </div>
                    </label>
                  </>
                )}

                {kind === "RENTAL_SERVICE" && (
                  <>
                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("RENTAL_LISTING")}
                        onChange={() => handleCapabilityToggle("RENTAL_LISTING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capRentalListingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capRentalListingDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("RENTAL_INVENTORY")}
                        onChange={() => handleCapabilityToggle("RENTAL_INVENTORY")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capRentalInventoryTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capRentalInventoryDesc")}
                        </span>
                      </div>
                    </label>

                    <label className="flex items-center gap-3 rounded-lg border border-border p-3 text-xs cursor-pointer hover:bg-muted/40">
                      <input
                        type="checkbox"
                        checked={selectedCapabilities.includes("RENTAL_BOOKING")}
                        onChange={() => handleCapabilityToggle("RENTAL_BOOKING")}
                        className="rounded border-border"
                      />
                      <div>
                        <span className="font-semibold block">{t("partner.wizard.capRentalBookingTitle")}</span>
                        <span className="text-muted-foreground text-[11px]">
                          {t("partner.wizard.capRentalBookingDesc")}
                        </span>
                      </div>
                    </label>
                  </>
                )}
              </div>
            )}

            <DialogFooter className="flex items-center justify-between sm:justify-between gap-2">
              {!editBusiness && step > 1 ? (
                <Button
                  type="button"
                  variant="outline"
                  size="sm"
                  onClick={() => setStep((s) => (s - 1) as 1 | 2)}
                  disabled={loading}
                >
                  <ArrowLeft className="mr-1.5 h-4 w-4" /> {t("common.back")}
                </Button>
              ) : (
                <div />
              )}

              {!editBusiness && step < 3 ? (
                <Button
                  type="button"
                  size="sm"
                  disabled={isResolvingPlace}
                  onClick={() => {
                    if (step === 2) {
                      if (!displayName.trim()) {
                        setError(t("partner.wizard.displayNameRequiredShort"));
                        return;
                      }
                      const isPlaceKind = kind === "HOTEL" || kind === "RESTAURANT" || kind === "RENTAL_SERVICE";
                      const stepDest = (selectedCity === "__custom__" ? customCity.trim() : selectedCity.trim())
                        || selectedPlace?.city?.trim()
                        || "";
                      if (isPlaceKind && (!stepDest || !customAddress.trim())) {
                        setError(t("partner.profileUpdate.citySelectionRequired"));
                        return;
                      }
                      if (isPlaceKind && !selectedPlace) {
                        setError(t("partner.location.required"));
                        return;
                      }
                    }
                    setError(null);
                    setStep((s) => (s + 1) as 2 | 3);
                  }}
                >
                  {t("partner.wizard.continue")} <ArrowRight className="ml-1.5 h-4 w-4" />
                </Button>
              ) : (
                <Button
                  type="button"
                  size="sm"
                  onClick={handleSubmit}
                  disabled={loading || isResolvingPlace || (!editBusiness && selectedCapabilities.length === 0)}
                >
                  {loading ? t("partner.profileUpdate.submitting") : editBusiness ? t("partner.profileUpdate.submit") : t("partner.wizard.submitApplication")}
                </Button>
              )}
            </DialogFooter>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
