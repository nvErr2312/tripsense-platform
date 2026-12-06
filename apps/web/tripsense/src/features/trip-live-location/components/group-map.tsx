"use client";

import * as React from "react";
import * as mapvinagl from "mapvina-gl";
import "mapvina-gl/dist/mapvina-gl.css";
import {
  renderMeetupMarker,
  renderMemberMarker,
  renderPickMarker,
} from "../utils/marker-element";
import type { LiveMeetup } from "../types";
import type { MemberView } from "../utils/view-model";

const MAPVINA_API_KEY = process.env.NEXT_PUBLIC_MAPVINA_API_KEY;
const STYLE_URL = MAPVINA_API_KEY
  ? `https://maps.mapvina.com/styles/v2/streets.json?key=${encodeURIComponent(MAPVINA_API_KEY)}`
  : null;

/** Plain raster map when no MapVina key is configured (local development). */
const FALLBACK_STYLE: mapvinagl.StyleSpecification = {
  version: 8,
  sources: {
    tiles: {
      type: "raster",
      tiles: ["https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png"],
      tileSize: 256,
      attribution:
        '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> &copy; CARTO',
    },
  },
  layers: [{ id: "tiles", type: "raster", source: "tiles" }],
};

const DEFAULT_CENTER: [number, number] = [108.2022, 16.0544];

export interface FocusPoint {
  lat: number;
  lng: number;
  /** Changes every time the same point should be focused again. */
  nonce: number;
}

export interface GroupMapProps {
  members: MemberView[];
  meetup: LiveMeetup | null;
  youLabel: string;
  selectedUserId: string | null;
  onSelectMember: (userId: string) => void;
  /** While true a click on the map picks a point for the flag. */
  pickMode: boolean;
  pickedPoint: { lat: number; lng: number } | null;
  onPickPoint: (point: { lat: number; lng: number }) => void;
  focusPoint: FocusPoint | null;
}

export function GroupMap(props: GroupMapProps) {
  const containerRef = React.useRef<HTMLDivElement | null>(null);
  const mapRef = React.useRef<mapvinagl.Map | null>(null);
  const memberMarkers = React.useRef(new Map<string, mapvinagl.Marker>());
  const meetupMarker = React.useRef<mapvinagl.Marker | null>(null);
  const pickMarker = React.useRef<mapvinagl.Marker | null>(null);
  const fitted = React.useRef(false);
  const latest = React.useRef(props);
  React.useEffect(() => {
    latest.current = props;
  });

  // Create the map once.
  React.useEffect(() => {
    if (!containerRef.current) return;
    const map = new mapvinagl.Map({
      container: containerRef.current,
      style: STYLE_URL ?? FALLBACK_STYLE,
      center: DEFAULT_CENTER,
      zoom: 12,
      attributionControl: { compact: true },
    });
    map.addControl(new mapvinagl.NavigationControl({ showCompass: false }), "top-right");
    map.on("click", (event) => {
      const current = latest.current;
      if (current.pickMode) {
        current.onPickPoint({ lat: event.lngLat.lat, lng: event.lngLat.lng });
      }
    });
    mapRef.current = map;
    const markers = memberMarkers.current;
    return () => {
      markers.forEach((marker) => marker.remove());
      markers.clear();
      meetupMarker.current?.remove();
      pickMarker.current?.remove();
      map.remove();
      mapRef.current = null;
      fitted.current = false;
    };
  }, []);

  // Members.
  React.useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    const seen = new Set<string>();
    for (const member of props.members) {
      seen.add(member.userId);
      let marker = memberMarkers.current.get(member.userId);
      if (!marker) {
        const element = document.createElement("div");
        element.addEventListener("click", (event) => {
          event.stopPropagation();
          latest.current.onSelectMember(member.userId);
        });
        marker = new mapvinagl.Marker({ element, anchor: "center" })
          .setLngLat([member.lng, member.lat])
          .addTo(map);
        memberMarkers.current.set(member.userId, marker);
      }
      marker.setLngLat([member.lng, member.lat]);
      renderMemberMarker(marker.getElement(), {
        color: member.color,
        initial: member.initial,
        label: member.isSelf ? props.youLabel : member.name,
        isSelf: member.isSelf,
        moving: member.movement === "moving",
        headingDeg: member.headingDeg,
        stale: member.stale,
      });
      marker.getElement().style.zIndex = member.isSelf ? "3" : "2";
    }
    memberMarkers.current.forEach((marker, id) => {
      if (!seen.has(id)) {
        marker.remove();
        memberMarkers.current.delete(id);
      }
    });

    // Show everyone once, then leave the camera to the user.
    if (!fitted.current && (props.members.length > 0 || props.meetup)) {
      const bounds = new mapvinagl.LngLatBounds();
      props.members.forEach((m) => bounds.extend([m.lng, m.lat]));
      if (props.meetup) bounds.extend([props.meetup.lng, props.meetup.lat]);
      if (props.members.length + (props.meetup ? 1 : 0) === 1) {
        map.jumpTo({ center: bounds.getCenter(), zoom: 15 });
      } else {
        map.fitBounds(bounds, { padding: 70, maxZoom: 16, duration: 0 });
      }
      fitted.current = true;
    }
  }, [props.members, props.meetup, props.youLabel]);

  // The flag.
  React.useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    if (!props.meetup) {
      meetupMarker.current?.remove();
      meetupMarker.current = null;
      return;
    }
    if (!meetupMarker.current) {
      meetupMarker.current = new mapvinagl.Marker({
        element: document.createElement("div"),
        anchor: "bottom",
      })
        .setLngLat([props.meetup.lng, props.meetup.lat])
        .addTo(map);
    }
    meetupMarker.current.setLngLat([props.meetup.lng, props.meetup.lat]);
    renderMeetupMarker(meetupMarker.current.getElement(), props.meetup.label);
  }, [props.meetup]);

  // The point being picked for a new flag.
  React.useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    if (!props.pickedPoint) {
      pickMarker.current?.remove();
      pickMarker.current = null;
      return;
    }
    if (!pickMarker.current) {
      pickMarker.current = new mapvinagl.Marker({
        element: document.createElement("div"),
        anchor: "center",
      })
        .setLngLat([props.pickedPoint.lng, props.pickedPoint.lat])
        .addTo(map);
      renderPickMarker(pickMarker.current.getElement());
    }
    pickMarker.current.setLngLat([props.pickedPoint.lng, props.pickedPoint.lat]);
  }, [props.pickedPoint]);

  // Move to the chosen member.
  React.useEffect(() => {
    const map = mapRef.current;
    if (!map || !props.selectedUserId) return;
    const member = latest.current.members.find((m) => m.userId === props.selectedUserId);
    if (member) map.flyTo({ center: [member.lng, member.lat], zoom: Math.max(map.getZoom(), 15), duration: 600 });
  }, [props.selectedUserId]);

  // Move to a requested point (the flag).
  React.useEffect(() => {
    const map = mapRef.current;
    if (!map || !props.focusPoint) return;
    map.flyTo({
      center: [props.focusPoint.lng, props.focusPoint.lat],
      zoom: Math.max(map.getZoom(), 15),
      duration: 600,
    });
  }, [props.focusPoint]);

  React.useEffect(() => {
    const canvas = mapRef.current?.getCanvas();
    if (canvas) canvas.style.cursor = props.pickMode ? "crosshair" : "";
  }, [props.pickMode]);

  return <div ref={containerRef} className="size-full min-h-[320px]" data-testid="group-map" />;
}
