(function () {
    if (window.__hdaWrapper) {
        return;
    }

    const BASE_STYLE_ID = "hda-wrapper-clean-css";
    const ACCENT_STYLE_ID = "hda-wrapper-accent-css";
    const CUSTOM_STYLE_ID = "hda-wrapper-custom-css";

    let state = {
        clean: true,
        theme: "light",
        focus: true,
        wide: false,
        baseCSS: "",
        accentCSS: "",
        customCSS: ""
    };

    let lastReportedUnread = -1;
    let lastCoursesSignature = "";

    function ensureStyleTag(id) {
        let el = document.getElementById(id);
        if (!el) {
            el = document.createElement("style");
            el.id = id;
            el.type = "text/css";
            const target = document.head || document.documentElement;
            if (target) {
                target.appendChild(el);
            }
        }
        return el;
    }

    function postBridgeMessage(payload) {
        try {
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hdaBridge) {
                window.webkit.messageHandlers.hdaBridge.postMessage(payload);
            }
        } catch (_) {}
    }

    function neutralizeHdaDarkmode() {
        if (!state.clean) return;
        if (document.body && document.body.classList.contains("darkmode")) {
            document.body.classList.remove("darkmode");
        }
        try {
            if (typeof window.switchDarkmode === "function" && !window.switchDarkmode.__hdaPatched) {
                const orig = window.switchDarkmode;
                const patched = function () {
                    if (state.clean) {
                        if (document.body) document.body.classList.remove("darkmode");
                        return;
                    }
                    return orig.apply(this, arguments);
                };
                patched.__hdaPatched = true;
                window.switchDarkmode = patched;
            }
            if (typeof window.darkmode_color_changer === "function" && !window.darkmode_color_changer.__hdaPatched) {
                const origCC = window.darkmode_color_changer;
                const patchedCC = function () {
                    if (state.clean) return;
                    return origCC.apply(this, arguments);
                };
                patchedCC.__hdaPatched = true;
                window.darkmode_color_changer = patchedCC;
            }
        } catch (_) {}
    }

    // Restore any elements previously adjusted for Dark Mode when switching back to Light/Original
    function restoreDarkModeSurfaces() {
        document.querySelectorAll("[data-hda-dark-bg]").forEach(function (el) {
            const orig = el.dataset.hdaOrigBg;
            if (orig) {
                el.style.backgroundColor = orig;
            } else {
                el.style.removeProperty("background-color");
            }
            delete el.dataset.hdaDarkBg;
            delete el.dataset.hdaOrigBg;
        });
        document.querySelectorAll("[data-hda-dark-fg]").forEach(function (el) {
            const orig = el.dataset.hdaOrigFg;
            if (orig) {
                el.style.color = orig;
            } else {
                el.style.removeProperty("color");
            }
            delete el.dataset.hdaDarkFg;
            delete el.dataset.hdaOrigFg;
        });
    }

    // Automatically heal hardcoded bright-white boxes & dark text inside Moodle content in Dark Mode
    function fixDarkModeInlineColors() {
        if (!document.body) return;
        if (!state.clean || state.theme !== "dark") {
            restoreDarkModeSurfaces();
            return;
        }

        const SKIP_TAGS = { IMG: 1, SVG: 1, CANVAS: 1, VIDEO: 1, AUDIO: 1, IFRAME: 1, INPUT: 1, TEXTAREA: 1, SELECT: 1, BUTTON: 1, OPTION: 1, SCRIPT: 1, STYLE: 1 };
        const roots = document.querySelectorAll("#topofscroll, #region-main, .drawercontent");

        roots.forEach(function (root) {
            const nodes = root.querySelectorAll("*");
            nodes.forEach(function (el) {
                if (SKIP_TAGS[el.tagName]) return;
                if (el.closest(".btn, .badge, .activityiconcontainer, .userpicture, .hda-native-login-btn, .qnbutton")) return;

                const cs = window.getComputedStyle(el);

                // 1. Heal bright-white / off-white surfaces
                const bg = cs.backgroundColor && cs.backgroundColor.match(/rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?/);
                if (bg) {
                    const alpha = bg[4] === undefined ? 1 : parseFloat(bg[4]);
                    const r = +bg[1], g = +bg[2], b = +bg[3];
                    const bgLum = 0.299 * r + 0.587 * g + 0.114 * b;
                    if (alpha > 0.35 && bgLum > 215 && !el.dataset.hdaDarkBg) {
                        el.dataset.hdaOrigBg = el.style.backgroundColor || "";
                        el.dataset.hdaDarkBg = "1";
                        el.style.setProperty("background-color", "transparent", "important");
                    }
                }

                // 2. Heal near-black text that becomes unreadable on dark surfaces
                if (!el.dataset.hdaDarkFg) {
                    const fg = cs.color && cs.color.match(/rgba?\((\d+),\s*(\d+),\s*(\d+)/);
                    if (fg) {
                        const fgLum = 0.299 * (+fg[1]) + 0.587 * (+fg[2]) + 0.114 * (+fg[3]);
                        if (fgLum < 75) {
                            el.dataset.hdaOrigFg = el.style.color || "";
                            el.dataset.hdaDarkFg = "1";
                            el.style.setProperty("color", "var(--hda-text-primary)", "important");
                        }
                    }
                }
            });
        });
    }

    // Observe unread notifications & messages in Moodle's top navbar for the macOS Dock icon badge
    function reportUnreadCount() {
        if (!document.body) return;
        const badges = document.querySelectorAll(".navbar .count-container");
        if (!badges.length) return;

        let total = 0;
        badges.forEach(function (el) {
            if (el.classList.contains("hidden") || el.classList.contains("d-none")) return;
            const cs = window.getComputedStyle(el);
            if (cs.display === "none" || cs.visibility === "hidden") return;
            const n = parseInt((el.textContent || "").trim(), 10);
            if (!isNaN(n) && n > 0) {
                total += n;
            }
        });

        if (total !== lastReportedUnread) {
            lastReportedUnread = total;
            postBridgeMessage({ action: "updateUnreadCount", total: total });
        }
    }

    // Harvest enrolled courses from Dashboard / Sidebar / Current Course for ⌘K Quick Switcher
    function harvestEnrolledCourses() {
        if (!document.body || document.body.classList.contains("notloggedin")) return;

        const found = new Map();
        const selectors = [
            ".block_myoverview a.coursename[href*='/course/view.php']",
            ".block_myoverview .coursename a[href*='/course/view.php']",
            ".block_recentlyaccessedcourses a.coursename[href*='/course/view.php']",
            "#hda_custom-menu-section a[href*='/course/view.php']"
        ];

        document.querySelectorAll(selectors.join(", ")).forEach(function (a) {
            try {
                const u = new URL(a.href, window.location.origin);
                const id = u.searchParams.get("id");
                if (!id || id === "1") return;
                const canonical = u.origin + "/course/view.php?id=" + id;

                // Extract clean visible course name (strip sr-only / visually-hidden spans)
                const clone = a.cloneNode(true);
                clone.querySelectorAll(".sr-only, .visually-hidden").forEach(function (s) { s.remove(); });
                const title = (clone.textContent || "").replace(/\s+/g, " ").trim();
                if (title.length >= 2) {
                    found.set(canonical, { title: title, url: canonical });
                }
            } catch (_) {}
        });

        // Also capture the currently open course page if visiting one directly
        if (window.location.pathname === "/course/view.php") {
            try {
                const u = new URL(window.location.href);
                const id = u.searchParams.get("id");
                const h1 = document.querySelector("#page-header h1");
                if (id && id !== "1" && h1) {
                    const canonical = u.origin + "/course/view.php?id=" + id;
                    const rawTitle = (h1.textContent || "")
                        .replace(/^(Kursübersicht:|Course Overview:)\s*/i, "")
                        .replace(/\s+/g, " ")
                        .trim();
                    if (rawTitle.length >= 2 && !found.has(canonical)) {
                        found.set(canonical, { title: rawTitle, url: canonical });
                    }
                }
            } catch (_) {}
        }

        if (found.size > 0) {
            const list = Array.from(found.values());
            const sig = list.map(function (c) { return c.url + ":" + c.title; }).sort().join("|");
            if (sig !== lastCoursesSignature) {
                lastCoursesSignature = sig;
                postBridgeMessage({ action: "updateCourses", courses: list });
            }
        }
    }

    // Leere Aktivitätskopf-Boxen (ohne Text, Bilder oder Bedienelemente) markieren,
    // damit das CSS sie ausblenden kann (Quiz, Forum, Board ohne Beschreibung).
    function markEmptyActivityHeaders() {
        const headers = document.querySelectorAll("#page .activity-header");
        headers.forEach(function (el) {
            const hasText = (el.textContent || "").trim().length > 0;
            const hasMedia = !!el.querySelector("img, svg, video, iframe, button, input, select, a[href]");
            el.classList.toggle("hda-empty", !hasText && !hasMedia);
        });
    }

    let maintenanceTimer = null;
    function scheduleMaintenance() {
        if (maintenanceTimer) clearTimeout(maintenanceTimer);
        maintenanceTimer = setTimeout(function () {
            maintenanceTimer = null;
            if (state.clean && state.theme === "dark") {
                fixDarkModeInlineColors();
            }
            markEmptyActivityHeaders();
            reportUnreadCount();
            harvestEnrolledCourses();
        }, 160);
    }

    function refreshNavbarOverflow() {
        try {
            window.dispatchEvent(new Event("resize"));
        } catch (_) {}
    }

    function applyDOM() {
        const root = document.documentElement;
        if (!root) return;

        root.dataset.hdaClean = state.clean ? "true" : "false";
        root.dataset.hdaTheme = state.theme === "dark" ? "dark" : "light";
        root.dataset.hdaFocus = state.focus ? "true" : "false";
        root.dataset.hdaWide = state.wide ? "true" : "false";
        root.style.colorScheme = state.clean ? (state.theme === "dark" ? "dark" : "light") : "";

        const baseStyle = ensureStyleTag(BASE_STYLE_ID);
        baseStyle.textContent = state.clean ? state.baseCSS : "";

        const accentStyle = ensureStyleTag(ACCENT_STYLE_ID);
        accentStyle.textContent = state.clean ? state.accentCSS : "";

        const customStyle = ensureStyleTag(CUSTOM_STYLE_ID);
        customStyle.textContent = state.clean ? state.customCSS : "";

        neutralizeHdaDarkmode();
        requestAnimationFrame(function () {
            fixDarkModeInlineColors();
            markEmptyActivityHeaders();
            refreshNavbarOverflow();
            reportUnreadCount();
            harvestEnrolledCourses();
        });
    }

    // Keep style tags at the very end of <head> in strict order: base -> accent -> custom
    function keepStylesLast() {
        const head = document.head;
        if (!head) return;
        const baseStyle = document.getElementById(BASE_STYLE_ID);
        const accentStyle = document.getElementById(ACCENT_STYLE_ID);
        const customStyle = document.getElementById(CUSTOM_STYLE_ID);
        if (baseStyle) head.appendChild(baseStyle);
        if (accentStyle) head.appendChild(accentStyle);
        if (customStyle) head.appendChild(customStyle);
    }

    const classObserver = new MutationObserver(function () {
        if (state.clean) {
            neutralizeHdaDarkmode();
        }
    });

    const contentObserver = new MutationObserver(function () {
        scheduleMaintenance();
    });

    function startObserving() {
        if (document.body) {
            classObserver.observe(document.body, { attributes: true, attributeFilter: ["class"] });
            contentObserver.observe(document.body, { childList: true, subtree: true });
            neutralizeHdaDarkmode();
            keepStylesLast();
            scheduleMaintenance();
        } else {
            const docObs = new MutationObserver(function () {
                if (document.body) {
                    docObs.disconnect();
                    startObserving();
                }
            });
            docObs.observe(document.documentElement, { childList: true });
        }
    }

    function injectApplePasswordsButton() {
        const form = document.querySelector("form#login, form.login-form");
        if (!form || document.getElementById("hda-apple-passwords-btn")) return;

        const btn = document.createElement("button");
        btn.id = "hda-apple-passwords-btn";
        btn.type = "button";
        btn.className = "hda-native-login-btn";
        btn.innerHTML = '<span class="hda-key-icon" aria-hidden="true">🔑</span><span>Mit Apple Passwörtern anmelden</span>';
        btn.addEventListener("click", function (e) {
            e.preventDefault();
            postBridgeMessage({ action: "openNativeLogin" });
        });

        form.insertBefore(btn, form.firstChild);
    }

    function submitMoodleLogin(username, password) {
        const form = document.querySelector("form#login, form.login-form");
        if (!form) return false;

        const userInput = form.querySelector("#username, #login_username, input[name='username']");
        const passInput = form.querySelector("#password, #login_password, input[name='password']");
        if (!userInput || !passInput) return false;

        userInput.value = username;
        userInput.dispatchEvent(new Event("input", { bubbles: true }));
        userInput.dispatchEvent(new Event("change", { bubbles: true }));

        passInput.value = password;
        passInput.dispatchEvent(new Event("input", { bubbles: true }));
        passInput.dispatchEvent(new Event("change", { bubbles: true }));

        const submitBtn = form.querySelector("#loginbtn, button[type='submit'], input[type='submit']");
        if (submitBtn) {
            submitBtn.click();
        } else {
            form.submit();
        }
        return true;
    }

    function getLoginPageInfo() {
        const form = document.querySelector("form#login, form.login-form");
        const isLoginRoute = window.location.pathname.indexOf("/login/index.php") !== -1;
        const errEl = document.querySelector("#loginerrormessage, .loginerrors .alert-danger, .loginform .alert-danger");
        const errorText = errEl ? (errEl.textContent || "").trim() : "";
        return {
            hasForm: Boolean(form),
            isLoginRoute: isLoginRoute,
            errorText: errorText
        };
    }

    document.addEventListener("DOMContentLoaded", function () {
        keepStylesLast();
        neutralizeHdaDarkmode();
        fixDarkModeInlineColors();
        injectApplePasswordsButton();
        refreshNavbarOverflow();
        scheduleMaintenance();
    });

    window.addEventListener("load", function () {
        keepStylesLast();
        neutralizeHdaDarkmode();
        fixDarkModeInlineColors();
        injectApplePasswordsButton();
        setTimeout(refreshNavbarOverflow, 80);
        setTimeout(refreshNavbarOverflow, 350);
        scheduleMaintenance();
    });

    window.__hdaWrapper = {
        applyState: function (next) {
            if (typeof next.clean === "boolean") state.clean = next.clean;
            if (typeof next.theme === "string") state.theme = next.theme;
            if (typeof next.focus === "boolean") state.focus = next.focus;
            if (typeof next.wide === "boolean") state.wide = next.wide;
            if (typeof next.baseCSS === "string") state.baseCSS = next.baseCSS;
            if (typeof next.accentCSS === "string") state.accentCSS = next.accentCSS;
            if (typeof next.customCSS === "string") state.customCSS = next.customCSS;
            applyDOM();
            keepStylesLast();
            injectApplePasswordsButton();
        },
        submitLogin: submitMoodleLogin,
        getLoginPageInfo: getLoginPageInfo
    };

    startObserving();
})();
