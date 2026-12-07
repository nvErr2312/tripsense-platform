"use client";

import * as React from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { LandingHeader, LandingFooter } from "@/components/layout/landing";
import {
  LandingHero,
  LandingHowItWorks,
  LandingInspiration,
  LandingDestinationsSection,
  LandingAiChatDemo,
  LandingFeaturesGrid,
  LandingTestimonials,
  LandingUserGuide,
  useLandingData,
} from "@/features/explore";
import {
  AuthModal,
  safeInternalReturnUrl,
  useAuth,
  isUserAdmin,
  isUserPartner,
} from "@/features/auth";
import { AuthLoadingScreen } from "@/components/shared";

function LandingContent() {
  const router = useRouter();
  const searchParams = useSearchParams();
  const { status, isLoading, isAuthenticated, user } = useAuth();

  const isChecking =
    isLoading || status === "checking" || status === "initializing";

  const signinParam = searchParams.get("signin");
  const signupParam = searchParams.get("signup");
  const returnUrl = safeInternalReturnUrl(searchParams.get("returnUrl"));
  const initialEmail = searchParams.get("email");

  const [authModalDismissed, setAuthModalDismissed] = React.useState(false);
  const [activeMode, setActiveMode] = React.useState<
    "signin" | "signup" | null
  >(null);
  const [modalReturnUrl, setModalReturnUrl] = React.useState<string | null>(
    null,
  );

  // Authenticated User Route Rule:
  // If user is already authenticated, NEVER show landing page -> redirect to destination
  React.useEffect(() => {
    if (!isChecking && isAuthenticated) {
      const destination =
        modalReturnUrl ||
        returnUrl ||
        (isUserAdmin(user)
          ? "/admin"
          : isUserPartner(user)
            ? "/partner"
            : "/explore");
      router.replace(destination);
    }
  }, [
    isChecking,
    isAuthenticated,
    user,
    modalReturnUrl,
    returnUrl,
    router,
  ]);

  const {
    heroPlace,
    samplePlaces,
    popularPlaces,
    aiPreviewPlaces,
    featuredTripShare,
    isLoadingPlaces,
    isLoadingSocial,
  } = useLandingData(!isChecking && !isAuthenticated);

  const isParamPrompt =
    (signupParam === "true" || signinParam === "true") && !authModalDismissed;
  const authModalOpen = isParamPrompt || activeMode !== null;
  const authMode = activeMode ?? (signupParam === "true" ? "signup" : "signin");

  const handleOpenAuthModal = (
    mode: "signin" | "signup",
    nextReturnUrl?: string,
  ) => {
    setAuthModalDismissed(false);
    setModalReturnUrl(safeInternalReturnUrl(nextReturnUrl) ?? null);
    setActiveMode(mode);
  };

  const handleOpenChange = (open: boolean) => {
    if (!open) {
      setAuthModalDismissed(true);
      setActiveMode(null);
      setModalReturnUrl(null);
    }
  };

  // While checking auth status OR if already authenticated (redirecting):
  // Render AuthLoadingScreen. DO NOT render Landing Page!
  if (isChecking || isAuthenticated) {
    return <AuthLoadingScreen />;
  }

  return (
    <div className="min-h-screen flex flex-col bg-background text-foreground selection:bg-primary/20 selection:text-primary">
      <LandingHeader onOpenAuthModal={handleOpenAuthModal} />
      <main className="flex-1">
        <LandingHero
          heroPlace={heroPlace}
          isLoading={isLoadingPlaces}
          onSelectPlace={() => handleOpenAuthModal("signin", "/explore")}
          onOpenAuthModal={handleOpenAuthModal}
        />
        <LandingHowItWorks
          samplePlaces={samplePlaces}
          isLoading={isLoadingPlaces}
          onSelectPlace={() => handleOpenAuthModal("signin", "/explore")}
          onOpenAuthModal={handleOpenAuthModal}
        />
        <LandingUserGuide onOpenAuthModal={handleOpenAuthModal} />
        <LandingInspiration
          featuredTripShare={featuredTripShare}
          featuredPlace={heroPlace}
          isLoading={isLoadingPlaces && isLoadingSocial}
          onSelectPlace={() => handleOpenAuthModal("signin", "/explore")}
          onOpenAuthModal={handleOpenAuthModal}
        />
        <LandingDestinationsSection
          places={popularPlaces}
          isLoading={isLoadingPlaces}
          onSelectPlace={() => handleOpenAuthModal("signin", "/explore")}
          onOpenAuthModal={handleOpenAuthModal}
        />
        <LandingAiChatDemo
          places={aiPreviewPlaces}
          isLoading={isLoadingPlaces}
          onSelectPlace={() => handleOpenAuthModal("signin", "/ai-planner")}
        />
        <LandingFeaturesGrid />
        <LandingTestimonials />
      </main>
      <LandingFooter />

      <AuthModal
        open={authModalOpen}
        onOpenChange={handleOpenChange}
        initialMode={authMode}
        returnUrl={modalReturnUrl ?? returnUrl}
        initialEmail={initialEmail}
      />
    </div>
  );
}

export default function Home() {
  return (
    <React.Suspense fallback={<AuthLoadingScreen />}>
      <LandingContent />
    </React.Suspense>
  );
}
