/**
 * DOM for the map markers. Everything user-supplied goes in through textContent, never innerHTML,
 * so a display name or flag label can never inject markup.
 */

export interface MemberMarkerOptions {
  color: string;
  initial: string;
  /** Text under the dot: the member's name, or "You" for yourself. */
  label: string;
  isSelf: boolean;
  moving: boolean;
  headingDeg: number | null;
  stale: boolean;
}

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  style: Partial<CSSStyleDeclaration>,
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  Object.assign(node.style, style);
  if (text !== undefined) node.textContent = text;
  return node;
}

export function renderMemberMarker(root: HTMLElement, options: MemberMarkerOptions): HTMLElement {
  root.replaceChildren();
  root.setAttribute("data-live-member", "true");
  Object.assign(root.style, {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    pointerEvents: "auto",
    cursor: "pointer",
    opacity: options.stale ? "0.55" : "1",
  } satisfies Partial<CSSStyleDeclaration>);

  const size = options.isSelf ? 42 : 36;
  const dot = el("div", {
    position: "relative",
    width: `${size}px`,
    height: `${size}px`,
    borderRadius: "9999px",
    background: options.color,
    color: "#fff",
    fontWeight: "800",
    fontSize: "15px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    border: options.isSelf ? "4px solid #fff" : "3px solid #fff",
    boxShadow: options.isSelf
      ? `0 0 0 3px ${options.color}, 0 4px 10px rgba(0,0,0,.35)`
      : "0 3px 8px rgba(0,0,0,.3)",
  });
  dot.appendChild(el("span", {}, options.initial));

  if (options.moving && options.headingDeg !== null) {
    const arrow = el("div", {
      position: "absolute",
      top: "-9px",
      left: "50%",
      width: "0",
      height: "0",
      marginLeft: "-6px",
      borderLeft: "6px solid transparent",
      borderRight: "6px solid transparent",
      borderBottom: `10px solid ${options.color}`,
      transformOrigin: `6px ${size / 2 + 9}px`,
      transform: `rotate(${Math.round(options.headingDeg)}deg)`,
    });
    arrow.setAttribute("data-heading", String(Math.round(options.headingDeg)));
    dot.appendChild(arrow);
  }
  root.appendChild(dot);

  root.appendChild(
    el(
      "div",
      {
        marginTop: "4px",
        maxWidth: "96px",
        overflow: "hidden",
        textOverflow: "ellipsis",
        whiteSpace: "nowrap",
        padding: "1px 7px",
        borderRadius: "9999px",
        background: "rgba(255,255,255,.95)",
        color: "#1f2937",
        fontSize: "11px",
        fontWeight: options.isSelf ? "800" : "600",
        boxShadow: "0 1px 4px rgba(0,0,0,.25)",
      },
      options.label,
    ),
  );
  return root;
}

export function renderMeetupMarker(root: HTMLElement, label: string | null): HTMLElement {
  root.replaceChildren();
  root.setAttribute("data-live-meetup", "true");
  Object.assign(root.style, {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
  } satisfies Partial<CSSStyleDeclaration>);
  const flag = el("div", { position: "relative", width: "30px", height: "40px" });
  flag.appendChild(
    el("div", {
      position: "absolute",
      left: "6px",
      top: "0",
      width: "3px",
      height: "40px",
      background: "#374151",
      borderRadius: "2px",
    }),
  );
  flag.appendChild(
    el("div", {
      position: "absolute",
      left: "9px",
      top: "2px",
      width: "20px",
      height: "15px",
      background: "#E8590C",
      clipPath: "polygon(0 0, 100% 25%, 100% 75%, 0 100%)",
    }),
  );
  root.appendChild(flag);
  if (label) {
    root.appendChild(
      el(
        "div",
        {
          marginTop: "2px",
          maxWidth: "140px",
          overflow: "hidden",
          textOverflow: "ellipsis",
          whiteSpace: "nowrap",
          padding: "1px 8px",
          borderRadius: "9999px",
          background: "#E8590C",
          color: "#fff",
          fontSize: "11px",
          fontWeight: "700",
        },
        label,
      ),
    );
  }
  return root;
}

export function renderPickMarker(root: HTMLElement): HTMLElement {
  root.replaceChildren();
  root.setAttribute("data-live-pick", "true");
  Object.assign(root.style, {
    width: "18px",
    height: "18px",
    borderRadius: "9999px",
    border: "3px solid #E8590C",
    background: "rgba(232,89,12,.25)",
  } satisfies Partial<CSSStyleDeclaration>);
  return root;
}
