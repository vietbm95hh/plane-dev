/**
 * Copyright (c) 2023-present Plane Software, Inc. and contributors
 * SPDX-License-Identifier: AGPL-3.0-only
 * See the LICENSE file for details.
 */

import type { ReactNode } from "react";
import { useEffect } from "react";
import { observer } from "mobx-react";
import { useParams } from "next/navigation";
import { useTheme } from "next-themes";
// helpers
import { clearCustomTheme } from "@gtinx-plane/utils";
import { getTimeBasedTheme, TIME_BASED_THEME_CHECK_INTERVAL_MS } from "@/lib/time-based-theme";
// hooks
import { useAppTheme } from "@/hooks/store/use-app-theme";
import { useRouterParams } from "@/hooks/store/use-router-params";

type TStoreWrapper = {
  children: ReactNode;
};

function StoreWrapper(props: TStoreWrapper) {
  const { children } = props;
  // theme
  const { setTheme } = useTheme();
  // router
  const params = useParams();
  // store hooks
  const { setQuery } = useRouterParams();
  const { sidebarCollapsed, toggleSidebar } = useAppTheme();

  /**
   * Sidebar collapsed fetching from local storage
   */
  useEffect(() => {
    const localValue = localStorage && localStorage.getItem("app_sidebar_collapsed");
    const localBoolValue = localValue === "true";
    if (localValue && sidebarCollapsed === undefined) toggleSidebar(localBoolValue);
  }, [sidebarCollapsed, toggleSidebar]);

  /**
   * Time-based theme: light from 06:00 to 17:30, dark outside that window (local time).
   * Re-checked periodically and on focus so a long-open tab switches automatically at the boundary.
   */
  useEffect(() => {
    // Custom theme CSS variables must not override the scheduled light/dark palette.
    clearCustomTheme();

    let appliedTheme: "light" | "dark" | undefined;
    const applyScheduledTheme = () => {
      const scheduledTheme = getTimeBasedTheme();
      if (scheduledTheme !== appliedTheme) {
        appliedTheme = scheduledTheme;
        setTheme(scheduledTheme);
      }
    };
    const handleVisibilityChange = () => {
      if (document.visibilityState === "visible") applyScheduledTheme();
    };

    applyScheduledTheme();
    const intervalId = window.setInterval(applyScheduledTheme, TIME_BASED_THEME_CHECK_INTERVAL_MS);
    window.addEventListener("focus", applyScheduledTheme);
    document.addEventListener("visibilitychange", handleVisibilityChange);

    return () => {
      window.clearInterval(intervalId);
      window.removeEventListener("focus", applyScheduledTheme);
      document.removeEventListener("visibilitychange", handleVisibilityChange);
    };
  }, [setTheme]);

  useEffect(() => {
    if (!params) return;
    setQuery(params);
  }, [params, setQuery]);

  return <>{children}</>;
}

export default observer(StoreWrapper);
