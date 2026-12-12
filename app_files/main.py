import os
import re
import sys
import time
import shutil
import zipfile
import tempfile
import threading
import subprocess
import urllib.request
import xml.etree.ElementTree as ET
import tkinter as tk
from tkinter import ttk, filedialog, messagebox, scrolledtext


PLATFORM_TOOLS_URL = "https://dl.google.com/android/repository/platform-tools-latest-windows.zip"
TP_PACKAGE_NAME = "top.canyie.transitionplayer"


def get_base_dir() -> str:
    """Resolve resource directory for both .py script and PyInstaller .exe."""
    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        return sys._MEIPASS
    return os.path.dirname(os.path.abspath(__file__))


def get_work_dir() -> str:
    """Resolve directory where the executable or script lives."""
    if getattr(sys, "frozen", False):
        return os.path.dirname(os.path.abspath(sys.executable))
    return os.path.dirname(os.path.abspath(__file__))


class ZTweaksApp(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title("Z-Tweaks — OxygenOS Transition & ADB Optimizer")
        self.geometry("860x780")
        self.minsize(820, 730)
        self.configure(bg="#111218")

        self.is_running = False
        self.tp_restricted_by_patch = False
        self.detected_security_patch = ""
        self.adb_path = self._locate_adb()
        self._header_img = None
        self._app_icon_img = None

        # Auto-detect bundled or local Transition Player payload files
        self.tp_sh_var = tk.StringVar(value=self._find_asset("tp.sh") or "")
        self.tp_start_var = tk.StringVar(value=self._find_asset("tp-start.sh") or "")
        self.apk_path_var = tk.StringVar(value=self._find_asset("Transition Player.apk") or "")

        self._apply_window_icon()
        self._setup_styles()
        self._build_ui()
        self.after(300, self.detect_device_async)

    def _apply_window_icon(self):
        """Set Z-Tweaks window and taskbar icon."""
        ico_path = self._find_asset("z_tweaks.ico")
        png_path = self._find_asset("z_tweaks.png")
        try:
            if ico_path and os.name == "nt":
                self.iconbitmap(default=ico_path)
        except Exception:
            pass
        try:
            if png_path:
                self._app_icon_img = tk.PhotoImage(file=png_path)
                self.iconphoto(True, self._app_icon_img)
        except Exception:
            pass

    def _locate_adb(self) -> str:
        """Find adb.exe in local/bundled platform-tools first, then system PATH."""
        candidates = [
            os.path.join(get_work_dir(), "platform-tools", "adb.exe"),
            os.path.join(get_base_dir(), "platform-tools", "adb.exe"),
            os.path.join(get_work_dir(), "adb.exe"),
            os.path.join(get_base_dir(), "adb.exe"),
        ]
        for path in candidates:
            if os.path.isfile(path):
                return path
        return "adb"

    def _find_asset(self, filename: str) -> str | None:
        """Find script, icon, or APK in working folder, bundled PyInstaller dir, or Downloads."""
        search_dirs = [
            get_work_dir(),
            get_base_dir(),
            os.path.join(os.path.expanduser("~"), "Downloads"),
        ]
        for folder in search_dirs:
            full = os.path.join(folder, filename)
            if os.path.isfile(full):
                return full
        return None

    def _find_preset(self, preset_filename: str) -> str | None:
        """Locate bundled ADB optimizer preset script inside presets/ directory."""
        search_dirs = [
            os.path.join(get_work_dir(), "presets"),
            os.path.join(get_base_dir(), "presets"),
            get_work_dir(),
            get_base_dir(),
        ]
        for folder in search_dirs:
            full = os.path.join(folder, preset_filename)
            if os.path.isfile(full):
                return full
        return None

    def _setup_styles(self):
        style = ttk.Style(self)
        style.theme_use("clam")
        style.configure("TFrame", background="#111218")
        style.configure("Card.TFrame", background="#191b24", relief="flat")
        style.configure("TLabel", background="#111218", foreground="#e6e9ef", font=("Segoe UI", 10))
        style.configure("Card.TLabel", background="#191b24", foreground="#e6e9ef", font=("Segoe UI", 9))
        style.configure("CardBold.TLabel", background="#191b24", foreground="#ffffff", font=("Segoe UI", 10, "bold"))
        style.configure("CardSection.TLabel", background="#191b24", foreground="#c4b5fd", font=("Segoe UI", 8, "bold"))
        style.configure("Header.TLabel", background="#111218", foreground="#ffffff", font=("Segoe UI", 16, "bold"))
        style.configure("Sub.TLabel", background="#111218", foreground="#949bb0", font=("Segoe UI", 9))
        style.configure("TCheckbutton", background="#191b24", foreground="#e6e9ef", font=("Segoe UI", 9))
        style.map("TCheckbutton", background=[("active", "#191b24")])
        style.configure("TButton", font=("Segoe UI", 9, "bold"), padding=6)
        style.configure(
            "Accent.TButton",
            font=("Segoe UI", 10, "bold"),
            padding=9,
            background="#7c3aed",
            foreground="#ffffff",
        )
        style.map(
            "Accent.TButton",
            background=[("active", "#6d28d9"), ("disabled", "#2b283d")],
            foreground=[("disabled", "#6b7280")],
        )
        style.configure("Horizontal.TProgressbar", troughcolor="#191b24", background="#8b5cf6", thickness=10)

    def _build_ui(self):
        # Header with Z-Tweaks Logo
        header_frame = ttk.Frame(self)
        header_frame.pack(fill="x", padx=20, pady=(14, 6))

        header_png = self._find_asset("z_tweaks_header.png")
        if header_png:
            try:
                self._header_img = tk.PhotoImage(file=header_png)
                logo_lbl = tk.Label(header_frame, image=self._header_img, bg="#111218", borderwidth=0)
                logo_lbl.pack(side="left", padx=(0, 12))
            except Exception:
                pass

        title_col = ttk.Frame(header_frame)
        title_col.pack(side="left", fill="x", expand=True)
        ttk.Label(title_col, text="Z-Tweaks — OxygenOS Transition & ADB Optimizer", style="Header.TLabel").pack(anchor="w")
        ttk.Label(
            title_col,
            text="Checks security patch compatibility, configures Transition Player (pre-June 2026), applies optimizer profiles, and compiles all apps.",
            style="Sub.TLabel",
        ).pack(anchor="w", pady=(2, 0))

        # Device Info Card
        info_card = ttk.Frame(self, style="Card.TFrame", padding=12)
        info_card.pack(fill="x", padx=20, pady=5)

        self.device_var = tk.StringVar(value="Device: Scanning...")
        self.oos_var = tk.StringVar(value="OxygenOS Version: —")
        self.patch_var = tk.StringVar(value="Android Security Patch: —")
        self.status_var = tk.StringVar(value="Status: Checking ADB...")

        ttk.Label(info_card, textvariable=self.device_var, style="CardBold.TLabel").grid(row=0, column=0, sticky="w", padx=4, pady=2)
        ttk.Label(info_card, textvariable=self.oos_var, style="Card.TLabel").grid(row=1, column=0, sticky="w", padx=4, pady=2)
        ttk.Label(info_card, textvariable=self.patch_var, style="Card.TLabel").grid(row=2, column=0, sticky="w", padx=4, pady=2)
        ttk.Label(info_card, textvariable=self.status_var, style="Card.TLabel").grid(row=3, column=0, sticky="w", padx=4, pady=2)

        btn_col = ttk.Frame(info_card, style="Card.TFrame")
        btn_col.grid(row=0, column=1, rowspan=4, sticky="e", padx=4)
        ttk.Button(btn_col, text="Refresh Device", command=self.detect_device_async).pack(fill="x", pady=(0, 4))
        self.dl_adb_btn = ttk.Button(btn_col, text="Download ADB Tools", command=self.download_adb_async)
        self.dl_adb_btn.pack(fill="x")
        info_card.columnconfigure(0, weight=1)

        # Transition Player Files Card
        files_card = ttk.Frame(self, style="Card.TFrame", padding=12)
        files_card.pack(fill="x", padx=20, pady=5)
        self.files_card_header = ttk.Label(
            files_card, text="TRANSITION PLAYER PAYLOAD FILES (READY)", style="CardSection.TLabel"
        )
        self.files_card_header.grid(row=0, column=0, columnspan=3, sticky="w", pady=(0, 6))

        self.tp_file_widgets = []
        self.tp_file_widgets.extend(
            self._add_file_row(files_card, 1, "tp.sh:", self.tp_sh_var, [("Shell Script", "*.sh"), ("All Files", "*.*")])
        )
        self.tp_file_widgets.extend(
            self._add_file_row(files_card, 2, "tp-start.sh:", self.tp_start_var, [("Shell Script", "*.sh"), ("All Files", "*.*")])
        )
        self.tp_file_widgets.extend(
            self._add_file_row(
                files_card, 3, "Transition Player.apk:", self.apk_path_var, [("Android APK", "*.apk"), ("All Files", "*.*")]
            )
        )
        files_card.columnconfigure(1, weight=1)

        # Optimization Modules & Execution Options Card
        opt_card = ttk.Frame(self, style="Card.TFrame", padding=12)
        opt_card.pack(fill="x", padx=20, pady=5)

        ttk.Label(opt_card, text="OXYGENOS TRANSITION & SYSTEM COMPILATION", style="CardSection.TLabel").grid(
            row=0, column=0, sticky="w", pady=(0, 4)
        )
        ttk.Label(opt_card, text="SELECTED ADB OPTIMIZER PROFILES (5 KEPT)", style="CardSection.TLabel").grid(
            row=0, column=1, sticky="w", padx=(18, 0), pady=(0, 4)
        )

        # Left Column: Transition Player + System Compilation + Reboot
        self.run_tp_setup_var = tk.BooleanVar(value=True)
        self.install_apk_var = tk.BooleanVar(value=True)
        self.compile_apps_var = tk.BooleanVar(value=True)
        self.reboot_after_var = tk.BooleanVar(value=True)
        self.compile_mode_var = tk.StringVar(value="everything")

        self.chk_run_tp = ttk.Checkbutton(
            opt_card,
            text="Run Transition Player Setup & Material UI (Steps 1–7)",
            variable=self.run_tp_setup_var,
        )
        self.chk_run_tp.grid(row=1, column=0, sticky="w", pady=2)

        self.chk_install_apk = ttk.Checkbutton(
            opt_card,
            text="Install / update Transition Player.apk",
            variable=self.install_apk_var,
        )
        self.chk_install_apk.grid(row=2, column=0, sticky="w", pady=2)

        ttk.Checkbutton(
            opt_card,
            text="Compile all apps present in the system (pm compile + bg-dexopt)",
            variable=self.compile_apps_var,
        ).grid(row=3, column=0, sticky="w", pady=2)

        mode_row = ttk.Frame(opt_card, style="Card.TFrame")
        mode_row.grid(row=4, column=0, sticky="w", padx=(22, 0), pady=2)
        ttk.Label(mode_row, text="Compile Mode:", style="Card.TLabel").pack(side="left", padx=(0, 6))
        mode_combo = ttk.Combobox(
            mode_row,
            textvariable=self.compile_mode_var,
            values=["everything", "speed-profile", "speed"],
            state="readonly",
            width=14,
        )
        mode_combo.pack(side="left")

        ttk.Checkbutton(
            opt_card,
            text="Reboot device automatically when finished",
            variable=self.reboot_after_var,
        ).grid(row=5, column=0, sticky="w", pady=2)

        # Right Column: Only the 5 selected profiles from adb-optimizer
        self.opt_balanced_var = tk.BooleanVar(value=True)
        self.opt_qualcomm_var = tk.BooleanVar(value=True)
        self.opt_lite_ps_var = tk.BooleanVar(value=True)
        self.opt_vulkan_var = tk.BooleanVar(value=True)

        ttk.Checkbutton(
            opt_card,
            text="Balanced Profile (1,496 scheduler, kernel & network tweaks)",
            variable=self.opt_balanced_var,
        ).grid(row=1, column=1, sticky="w", padx=(18, 0), pady=2)

        ttk.Checkbutton(
            opt_card,
            text="Qualcomm Only (11 Snapdragon MDP & SSR tweaks)",
            variable=self.opt_qualcomm_var,
        ).grid(row=2, column=1, sticky="w", padx=(18, 0), pady=2)

        ttk.Checkbutton(
            opt_card,
            text="Lite Power Saving (85 background freezer & ADPF tweaks)",
            variable=self.opt_lite_ps_var,
        ).grid(row=3, column=1, sticky="w", padx=(18, 0), pady=2)

        ttk.Checkbutton(
            opt_card,
            text="Vulkan Renderer (13 skiavkthreaded HWUI & RenderEngine tweaks)",
            variable=self.opt_vulkan_var,
        ).grid(row=4, column=1, sticky="w", padx=(18, 0), pady=2)

        ttk.Label(
            opt_card,
            text="Compile Profile: Included via 'Compile all apps' on left",
            style="Card.TLabel",
        ).grid(row=5, column=1, sticky="w", padx=(22, 0), pady=2)

        opt_card.columnconfigure(0, weight=1)
        opt_card.columnconfigure(1, weight=1)

        # Action & Progress
        action_frame = ttk.Frame(self)
        action_frame.pack(fill="x", padx=20, pady=6)

        self.start_btn = ttk.Button(
            action_frame, text="Start Z-Tweaks Automated Setup", style="Accent.TButton", command=self.start_automation
        )
        self.start_btn.pack(fill="x")

        self.progress = ttk.Progressbar(action_frame, mode="determinate", maximum=100)
        self.progress.pack(fill="x", pady=(8, 0))

        # Log Output
        log_frame = ttk.Frame(self)
        log_frame.pack(fill="both", expand=True, padx=20, pady=(4, 14))
        ttk.Label(log_frame, text="Execution Log:", style="Sub.TLabel").pack(anchor="w", pady=(0, 4))

        self.log_box = scrolledtext.ScrolledText(
            log_frame,
            bg="#0b0c10",
            fg="#cbd5e1",
            insertbackground="#ffffff",
            font=("Consolas", 9),
            relief="flat",
            state="disabled",
        )
        self.log_box.pack(fill="both", expand=True)

    def _add_file_row(self, parent, row: int, label_text: str, var: tk.StringVar, filetypes: list):
        ttk.Label(parent, text=label_text, style="Card.TLabel", width=20).grid(row=row, column=0, sticky="w", pady=2)
        entry = tk.Entry(
            parent,
            textvariable=var,
            bg="#0f1117",
            fg="#e2e8f0",
            insertbackground="#ffffff",
            relief="flat",
            font=("Segoe UI", 9),
        )
        entry.grid(row=row, column=1, sticky="ew", padx=(4, 6), ipady=3)

        def _browse():
            chosen = filedialog.askopenfilename(title=f"Select {label_text.rstrip(':')}", filetypes=filetypes)
            if chosen:
                var.set(chosen)

        btn = ttk.Button(parent, text="Browse", command=_browse)
        btn.grid(row=row, column=2, sticky="e")
        return [entry, btn]

    def log(self, message: str):
        def _append():
            self.log_box.configure(state="normal")
            self.log_box.insert("end", message + "\n")
            self.log_box.see("end")
            self.log_box.configure(state="disabled")

        self.after(0, _append)

    def set_progress(self, value: int, status_text: str | None = None):
        def _update():
            self.progress["value"] = value
            if status_text:
                self.status_var.set(f"Status: {status_text}")

        self.after(0, _update)

    def download_adb_async(self):
        if self.is_running:
            return
        self.dl_adb_btn.configure(state="disabled")
        threading.Thread(target=self._download_adb_worker, daemon=True).start()

    def _download_adb_worker(self):
        dest_dir = get_work_dir()
        zip_path = os.path.join(dest_dir, "platform-tools-latest-windows.zip")
        try:
            self.log("Downloading official Google Android Platform Tools (ADB)...")
            self.set_progress(10, "Downloading ADB platform-tools...")
            urllib.request.urlretrieve(PLATFORM_TOOLS_URL, zip_path)

            self.log("Extracting platform-tools...")
            with zipfile.ZipFile(zip_path, "r") as zf:
                zf.extractall(dest_dir)

            if os.path.isfile(zip_path):
                os.remove(zip_path)

            self.adb_path = self._locate_adb()
            self.log(f"ADB ready at: {self.adb_path}")
            self.set_progress(0, "ADB installed — scanning device...")
            self.detect_device_async()
        except Exception as exc:
            self.log(f"[ERROR] Failed to download ADB: {exc}")
            self.set_progress(0, "ADB download failed")
        finally:
            self.after(0, lambda: self.dl_adb_btn.configure(state="normal"))

    def run_adb(self, args: list[str], timeout: int = 30) -> tuple[int, str, str]:
        cmd = [self.adb_path] + args
        creationflags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=timeout,
                creationflags=creationflags,
            )
            return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
        except FileNotFoundError:
            return -1, "", "adb.exe not found. Click 'Download ADB Tools' or place platform-tools next to Z-Tweaks."
        except subprocess.TimeoutExpired:
            return -2, "", f"Command timed out: {' '.join(args)}"

    def get_prop(self, prop_name: str) -> str:
        _, out, _ = self.run_adb(["shell", "getprop", prop_name])
        return out.strip()

    @staticmethod
    def is_security_patch_june_2026_or_newer(patch_str: str) -> tuple[bool, tuple[int, int, int] | None]:
        """
        Parse ro.build.version.security_patch (e.g. '2026-06-01' or '2026-06-05').
        Returns (True, (year, month, day)) if patch date >= June 1, 2026; else (False, parsed_tuple).
        """
        if not patch_str:
            return False, None
        m = re.search(r"(\d{4})[-/.](\d{1,2})(?:[-/.](\d{1,2}))?", patch_str.strip())
        if not m:
            return False, None
        year = int(m.group(1))
        month = int(m.group(2))
        day = int(m.group(3)) if m.group(3) else 1
        parsed = (year, month, day)
        return (parsed >= (2026, 6, 1)), parsed

    def _apply_security_patch_policy(self, restricted: bool, patch_str: str):
        """
        If security patch is June 2026 or newer, lock and uncheck Transition Player setup,
        APK installation, and file push controls so only ADB optimizations and Compile remain available.
        """
        self.tp_restricted_by_patch = restricted
        self.detected_security_patch = patch_str

        if restricted:
            self.run_tp_setup_var.set(False)
            self.install_apk_var.set(False)
            self.chk_run_tp.configure(
                state="disabled",
                text="Run Transition Player Setup & Material UI (Blocked: June 2026+ patch)",
            )
            self.chk_install_apk.configure(
                state="disabled",
                text="Install / update Transition Player.apk (Blocked: June 2026+ patch)",
            )
            self.files_card_header.configure(
                text="TRANSITION PLAYER PAYLOAD FILES (DISABLED ON JUNE 2026+ SECURITY PATCH)"
            )
            for w in self.tp_file_widgets:
                w.configure(state="disabled")
        else:
            self.chk_run_tp.configure(
                state="normal",
                text="Run Transition Player Setup & Material UI (Steps 1–7)",
            )
            self.chk_install_apk.configure(
                state="normal",
                text="Install / update Transition Player.apk",
            )
            self.files_card_header.configure(text="TRANSITION PLAYER PAYLOAD FILES (READY)")
            for w in self.tp_file_widgets:
                w.configure(state="normal")

    def detect_oxygenos_info(self) -> dict:
        """Query OxygenOS / Oplus build properties, Android version, and security patch date."""
        model = (
            self.get_prop("ro.product.marketname")
            or self.get_prop("ro.vendor.oplus.market.name")
            or self.get_prop("ro.product.model")
            or "Unknown Device"
        )
        oplus_rom = self.get_prop("ro.build.version.oplusrom")
        rom_ver = self.get_prop("ro.rom.version")
        display_id = self.get_prop("ro.build.display.id")
        android_ver = self.get_prop("ro.build.version.release")
        security_patch = (
            self.get_prop("ro.build.version.security_patch")
            or self.get_prop("ro.vendor.build.security_patch")
            or ""
        )

        raw_version = oplus_rom or rom_ver or display_id or "Unknown"
        match = re.search(r"(\d+)(?:\.\d+)+", raw_version)
        major_version = int(match.group(1)) if match else None
        patch_restricted, _ = self.is_security_patch_june_2026_or_newer(security_patch)

        return {
            "model": model,
            "raw_version": raw_version,
            "major_version": major_version,
            "android_version": android_ver,
            "security_patch": security_patch,
            "patch_restricted": patch_restricted,
        }

    def detect_device_async(self):
        threading.Thread(target=self._detect_device_worker, daemon=True).start()

    def _detect_device_worker(self):
        self.adb_path = self._locate_adb()
        code, out, err = self.run_adb(["devices"])
        if code != 0:
            self.after(0, lambda: self.device_var.set("Device: ADB Not Found"))
            self.after(0, lambda: self.patch_var.set("Android Security Patch: —"))
            self.after(0, lambda: self.status_var.set(f"Status: {err}"))
            self.after(0, lambda: self._apply_security_patch_policy(False, ""))
            return

        lines = [line.strip() for line in out.splitlines()[1:] if line.strip()]
        if not lines:
            self.after(0, lambda: self.device_var.set("Device: No device connected"))
            self.after(0, lambda: self.oos_var.set("OxygenOS Version: —"))
            self.after(0, lambda: self.patch_var.set("Android Security Patch: —"))
            self.after(0, lambda: self.status_var.set("Status: Connect phone with USB Debugging enabled"))
            self.after(0, lambda: self._apply_security_patch_policy(False, ""))
            return

        parts = lines[0].split()
        serial = parts[0]
        state = parts[1] if len(parts) > 1 else "unknown"
        if state != "device":
            self.after(0, lambda: self.device_var.set(f"Device: {serial} ({state})"))
            self.after(0, lambda: self.patch_var.set("Android Security Patch: —"))
            self.after(0, lambda: self.status_var.set("Status: Accept 'Allow USB debugging' prompt on phone"))
            self.after(0, lambda: self._apply_security_patch_policy(False, ""))
            return

        info = self.detect_oxygenos_info()
        ver_label = f"{info['raw_version']} (Android {info['android_version']})"
        if info["major_version"] is not None:
            ver_label = f"OxygenOS {info['major_version']} [{info['raw_version']}] (Android {info['android_version']})"

        patch_raw = info["security_patch"] or "Unknown"
        if info["patch_restricted"]:
            patch_label = f"Android Security Patch: {patch_raw} (June 2026+ — Transition Player Restricted)"
        else:
            patch_label = f"Android Security Patch: {patch_raw} (Compatible)"

        self.after(0, lambda: self.device_var.set(f"Device: {info['model']} ({serial})"))
        self.after(0, lambda: self.oos_var.set(f"OxygenOS Version: {ver_label}"))
        self.after(0, lambda: self.patch_var.set(patch_label))
        self.after(0, lambda: self._apply_security_patch_policy(info["patch_restricted"], patch_raw))

        if info["patch_restricted"]:
            self.after(
                0,
                lambda: self.status_var.set(
                    "Status: June 2026+ security patch detected — Only ADB Optimizations & Compile are available"
                ),
            )
        elif info["major_version"] is not None and info["major_version"] < 15:
            self.after(0, lambda: self.status_var.set("Warning: OxygenOS 15+ is recommended for Transition Player tweaks"))
        else:
            self.after(0, lambda: self.status_var.set("Status: Ready"))

    def start_automation(self):
        if self.is_running:
            return
        self.is_running = True
        self.start_btn.configure(state="disabled")
        threading.Thread(target=self._run_full_pipeline, daemon=True).start()

    def _push_unix_script(self, local_path: str, remote_path: str):
        """Normalize CRLF -> LF before pushing shell script to device."""
        with open(local_path, "rb") as f:
            raw = f.read().replace(b"\r\n", b"\n")

        tmp_dir = tempfile.mkdtemp(prefix="ztweaks_stage_")
        try:
            staged = os.path.join(tmp_dir, os.path.basename(remote_path))
            with open(staged, "wb") as f:
                f.write(raw)
            c, o, e = self.run_adb(["push", staged, remote_path])
            if c != 0:
                raise RuntimeError(f"Failed to push {os.path.basename(local_path)}: {e or o}")
        finally:
            shutil.rmtree(tmp_dir, ignore_errors=True)

    def _is_tp_installed(self) -> bool:
        _, out, _ = self.run_adb(["shell", "pm", "path", TP_PACKAGE_NAME])
        return out.startswith("package:")

    def _find_launcher_icon_center(self) -> tuple[int, int, str] | None:
        """Dump home screen UI via uiautomator to locate a clickable launcher app icon."""
        _, xml_out, _ = self.run_adb(
            ["shell", "uiautomator dump /data/local/tmp/tp_ui.xml >/dev/null && cat /data/local/tmp/tp_ui.xml"],
            timeout=15,
        )
        self.run_adb(["shell", "rm", "-f", "/data/local/tmp/tp_ui.xml"])
        if "<hierarchy" not in xml_out:
            return None

        xml_start = xml_out.find("<hierarchy")
        try:
            root = ET.fromstring(xml_out[xml_start:])
        except ET.ParseError:
            return None

        _, size_out, _ = self.run_adb(["shell", "wm", "size"])
        m_size = re.search(r"(\d+)x(\d+)", size_out)
        screen_w = int(m_size.group(1)) if m_size else 1080
        screen_h = int(m_size.group(2)) if m_size else 2400

        candidates = []
        for node in root.iter("node"):
            pkg = node.attrib.get("package", "")
            if "launcher" not in pkg.lower():
                continue
            clickable = node.attrib.get("clickable") == "true"
            label = (node.attrib.get("text") or node.attrib.get("content-desc") or "").strip()
            bounds = node.attrib.get("bounds", "")
            m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds)
            if not m or not clickable or not label:
                continue
            label_low = label.lower()
            if (
                label_low.startswith("folder")
                or "widget" in label_low
                or "search" in label_low
                or label_low.startswith("page ")
                or node.attrib.get("class") == "android.widget.EditText"
            ):
                continue

            x1, y1, x2, y2 = map(int, m.groups())
            w, h = x2 - x1, y2 - y1
            cx, cy = (x1 + x2) // 2, (y1 + y2) // 2

            if 60 <= w <= screen_w * 0.45 and 60 <= h <= screen_h * 0.25:
                if screen_h * 0.15 <= cy <= screen_h * 0.90:
                    candidates.append((cx, cy, label))

        if not candidates:
            return None

        preferred = ("settings", "calculator", "clock", "files", "gallery", "photos", "notes")
        for cx, cy, label in candidates:
            if any(p in label.lower() for p in preferred):
                return cx, cy, label
        return candidates[0]

    def _trigger_launcher_activation(self) -> bool:
        """
        TransitionPlayer captures the launcher's IApplicationThread when an app is launched
        FROM the launcher. Simulate a real launcher icon tap and verify `ok: active`.
        """
        self.run_adb(["shell", "input", "keyevent", "KEYCODE_WAKEUP"])
        time.sleep(0.4)
        self.run_adb(["shell", "input", "keyevent", "KEYCODE_HOME"])
        time.sleep(0.9)

        icon = self._find_launcher_icon_center()
        if not icon:
            # Swipe left to next home screen page in case page 1 only has widgets/folders
            self.run_adb(["shell", "input", "swipe", "900", "1200", "180", "1200", "250"])
            time.sleep(0.7)
            icon = self._find_launcher_icon_center()
        if icon:
            cx, cy, label = icon
            self.log(f'[Auto-Launch] Tapping launcher app icon "{label}" at ({cx}, {cy})...')
            self.run_adb(["shell", "input", "tap", str(cx), str(cy)])
            time.sleep(1.8)
            self.run_adb(["shell", "input", "keyevent", "KEYCODE_HOME"])
            time.sleep(0.8)
        else:
            self.log("[Auto-Launch] Could not read launcher icons (screen may be locked). Trying fallback launch...")
            self.run_adb(["shell", "monkey", "-p", TP_PACKAGE_NAME, "-c", "android.intent.category.LAUNCHER", "1"])
            time.sleep(1.5)
            self.run_adb(["shell", "input", "keyevent", "KEYCODE_HOME"])
            time.sleep(0.8)

        _, status_out, status_err = self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "status"])
        combined = (status_out or status_err).strip()
        self.log(f"Server status: {combined}")
        return "ok: active" in combined.lower()

    def _apply_optimizer_preset(self, label: str, preset_filename: str, tp_active: bool):
        """Push selected ADB optimizer preset to device and execute all commands cleanly."""
        preset_path = self._find_preset(preset_filename)
        if not preset_path:
            self.log(f"[WARNING] Preset file '{preset_filename}' not found, skipping {label}.")
            return

        with open(preset_path, "r", encoding="utf-8", errors="replace") as f:
            cmd_lines = [
                line.strip()
                for line in f
                if line.strip() and not line.strip().startswith("#")
            ]

        self.log(f"--- Applying {label} ({len(cmd_lines)} commands) ---")
        self.run_adb(["shell", "mkdir", "-p", "/data/local/tmp/zt_presets"])
        remote_script = f"/data/local/tmp/zt_presets/{preset_filename}"
        self._push_unix_script(preset_path, remote_script)
        self.run_adb(["shell", "chmod", "+x", remote_script])

        # Execute full preset script on-device in one fast batch
        c, o, e = self.run_adb(["shell", "sh", f"{remote_script} >/dev/null 2>&1"], timeout=120)
        if c == 0:
            self.log(f"[OK] {label}: Executed {len(cmd_lines)} commands on device.")
        else:
            self.log(f"[INFO] {label} finished with exit code {c} (non-supported props on this ROM are skipped safely).")

        # If TransitionPlayer daemon is active, also apply persist.* setprop entries via tp.sh exec
        if tp_active:
            persist_props = [
                line[len("setprop "):].strip()
                for line in cmd_lines
                if line.startswith("setprop persist.")
            ]
            if persist_props:
                self.log(f"  Applying {len(persist_props)} persist.* properties via TransitionPlayer...")
                for prop_kv in persist_props:
                    self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "exec", f"setprop {prop_kv}"])

    def _compile_all_system_apps(self, mode: str):
        """
        Compile all apps present in the system (matching Compile.sh + live progress),
        followed by pm bg-dexopt-job.
        """
        cmd = [self.adb_path, "shell", "pm", "compile", "-a", "-f", "-m", mode]
        creationflags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
        self.log(f"> adb shell pm compile -a -f -m {mode}")
        self.log("Compiling all apps present in the system (this usually takes 2–8 minutes)...")

        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            creationflags=creationflags,
        )
        if proc.stdout:
            for line in proc.stdout:
                clean = line.strip()
                if clean:
                    self.log(f"  {clean}")
        proc.wait()
        self.log(f"Package compilation finished (exit code {proc.returncode}).")

        self.log("> adb shell pm bg-dexopt-job")
        _, o, e = self.run_adb(["shell", "pm", "bg-dexopt-job"], timeout=180)
        if o or e:
            self.log(f"  {o or e}")
        self.log("[OK] All system & user apps compiled and optimized.")

    def _run_full_pipeline(self):
        tp_active = False
        try:
            self.set_progress(4, "Checking connected device...")
            code, out, err = self.run_adb(["get-state"])
            if code != 0 or "device" not in out:
                self.log(f"[ERROR] Device not ready: {err or out}")
                self.set_progress(0, "Failed — No authorized device")
                return

            # 1. Detect & verify OxygenOS version + Security Patch level
            info = self.detect_oxygenos_info()
            patch_display = info["security_patch"] or "Unknown"
            self.log(
                f"Detected: {info['model']} | OS: {info['raw_version']} | "
                f"Android {info['android_version']} | Security Patch: {patch_display}"
            )
            self.after(0, lambda: self._apply_security_patch_policy(info["patch_restricted"], patch_display))

            if info["patch_restricted"]:
                self.log(
                    f"[SECURITY PATCH CHECK] Security patch ({patch_display}) is June 2026 or newer."
                )
                self.log(
                    "[RESTRICTED] Transition Player setup, APK install, and tp.sh/tp-start.sh file push are blocked."
                )
                self.log(
                    "[ALLOWED] Proceeding with selected ADB Optimizer profiles and full system app compilation only."
                )

            # 2. OxygenOS Transition Player Setup (Steps 1–7 from guide — blocked on June 2026+ patch)
            if not info["patch_restricted"] and self.run_tp_setup_var.get():
                if info["major_version"] is not None and info["major_version"] < 15:
                    proceed = messagebox.askyesno(
                        "OxygenOS Version Warning",
                        f"Detected OxygenOS {info['major_version']} ({info['raw_version']}).\n"
                        "Transition Player requires OxygenOS 15 or newer.\n\nContinue anyway?",
                    )
                    if not proceed:
                        self.set_progress(0, "Aborted by user")
                        return

                tp_sh = self.tp_sh_var.get().strip()
                tp_start_sh = self.tp_start_var.get().strip()
                tp_apk = self.apk_path_var.get().strip()

                if not tp_sh or not os.path.isfile(tp_sh):
                    self.log("[ERROR] tp.sh not found. Select it using the Browse button.")
                    self.set_progress(0, "Failed — Missing tp.sh")
                    return

                if not tp_start_sh or not os.path.isfile(tp_start_sh):
                    self.log("[ERROR] tp-start.sh not found. Select it using the Browse button.")
                    self.set_progress(0, "Failed — Missing tp-start.sh")
                    return

                # Install Transition Player.apk
                if (self.install_apk_var.get() or not self._is_tp_installed()) and tp_apk and os.path.isfile(tp_apk):
                    self.set_progress(10, "Installing Transition Player.apk...")
                    self.log(f'> adb install -r "{os.path.basename(tp_apk)}"')
                    c, o, e = self.run_adb(["install", "-r", tp_apk], timeout=60)
                    self.log(o or e)
                    if c != 0 and ("INSTALL_FAILED_UPDATE_INCOMPATIBLE" in (o + e) or self._is_tp_installed()):
                        self.log("Updating Transition Player signature — uninstalling previous build first...")
                        self.run_adb(["uninstall", TP_PACKAGE_NAME], timeout=30)
                        c, o, e = self.run_adb(["install", tp_apk], timeout=60)
                        self.log(o or e)
                    if c != 0 and not self._is_tp_installed():
                        raise RuntimeError("Failed to install Transition Player.apk (top.canyie.transitionplayer)")

                if not self._is_tp_installed():
                    raise RuntimeError("top.canyie.transitionplayer is not installed on the device.")

                # Step 1: Push Scripts to /data/local/tmp/
                self.set_progress(16, "Step 1: Pushing tp-start.sh & tp.sh to /data/local/tmp/...")
                self.log('> adb push "tp-start.sh" /data/local/tmp/tp-start.sh')
                self._push_unix_script(tp_start_sh, "/data/local/tmp/tp-start.sh")
                self.log('> adb push "tp.sh" /data/local/tmp/tp.sh')
                self._push_unix_script(tp_sh, "/data/local/tmp/tp.sh")
                self.run_adb(["shell", "chmod", "+x", "/data/local/tmp/tp.sh", "/data/local/tmp/tp-start.sh"])

                # Step 2: Check initial server status
                self.set_progress(22, "Step 2: Checking initial server status...")
                self.log("> adb shell sh /data/local/tmp/tp.sh status")
                _, o, e = self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "status"])
                self.log(o or e)

                if "ok:" in (o + e).lower() or "inactive:" in (o + e).lower() or "no handle" in (o + e).lower():
                    self.log("Stopping existing server session before clean start...")
                    self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "exit"])
                    time.sleep(0.6)

                # Step 3: Start Background Daemon
                self.set_progress(28, "Step 3: Starting background daemon...")
                self.log("> adb shell sh /data/local/tmp/tp-start.sh")
                _, o, e = self.run_adb(["shell", "sh", "/data/local/tmp/tp-start.sh"])
                self.log(o or e)
                time.sleep(1.0)

                # Step 4: Auto-Launch App from Launcher & Verify Server Status
                self.set_progress(35, "Step 4: Launching app from launcher to capture handle...")
                tp_active = self._trigger_launcher_activation()
                if not tp_active:
                    self.log("Retrying launcher app tap...")
                    tp_active = self._trigger_launcher_activation()

                if not tp_active:
                    self.log("[ACTION NEEDED] Unlock phone & tap ANY app icon on home screen (waiting 20s)...")
                    self.set_progress(38, "Waiting for you to tap any app icon on phone...")
                    for _ in range(10):
                        time.sleep(2.0)
                        _, so, se = self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "status"])
                        if "ok: active" in (so or se).lower():
                            self.log(f"Server status: {(so or se).strip()}")
                            tp_active = True
                            break

                if not tp_active:
                    _, srv_log, _ = self.run_adb(["shell", "cat", "/data/local/tmp/tp-server.log"])
                    if srv_log:
                        self.log(f"[Server Log]\n{srv_log}")
                    raise RuntimeError("TransitionPlayer server did not become active. Ensure phone screen is unlocked.")

                # Step 5: Configure Animation Parameters
                self.set_progress(45, "Step 5: Configuring animation parameters...")
                self.log('> adb shell sh /data/local/tmp/tp.sh exec "getprop persist.sys.oplus.anim_level"')
                _, o, e = self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "exec", "getprop persist.sys.oplus.anim_level"])
                self.log(f"Previous anim_level: {o or e}")

                self.log('> adb shell sh /data/local/tmp/tp.sh exec "setprop persist.sys.oplus.anim_level 1"')
                _, o, e = self.run_adb(["shell", "sh", "/data/local/tmp/tp.sh", "exec", "setprop persist.sys.oplus.anim_level 1"])
                self.log(o or e or "Applied persist.sys.oplus.anim_level = 1")

                _, verify_prop, _ = self.run_adb(["shell", "getprop", "persist.sys.oplus.anim_level"])
                self.log(f"Verified persist.sys.oplus.anim_level = {verify_prop}")

            # 3. Apply Selected ADB Optimizer Profiles (Balanced, Qualcomm Only, Lite Power Saving, Vulkan)
            selected_profiles = []
            if self.opt_balanced_var.get():
                selected_profiles.append(("Balanced Profile", "Balanced.sh"))
            if self.opt_qualcomm_var.get():
                selected_profiles.append(("Qualcomm Only Profile", "Qualcom_only.sh"))
            if self.opt_lite_ps_var.get():
                selected_profiles.append(("Lite Power Saving Profile", "Lite_ps.sh"))
            if self.opt_vulkan_var.get():
                selected_profiles.append(("Vulkan Renderer Profile", "Vulkan.sh"))

            if selected_profiles:
                base_p = 52
                step_p = 22 // max(1, len(selected_profiles))
                for idx, (label, fname) in enumerate(selected_profiles):
                    self.set_progress(base_p + (idx * step_p), f"Applying {label}...")
                    self._apply_optimizer_preset(label, fname, tp_active)
                self.run_adb(["shell", "rm", "-rf", "/data/local/tmp/zt_presets"])

            # 4. Step 6 & 7: Restart Launcher/SystemUI & Enable Material UI Effects (Transition Player only)
            if not info["patch_restricted"] and self.run_tp_setup_var.get():
                self.set_progress(76, "Step 6: Restarting Launcher & SystemUI...")
                self.log("> adb shell am force-stop com.android.launcher")
                self.run_adb(["shell", "am", "force-stop", "com.android.launcher"])

                self.log("> adb shell am crash com.android.systemui")
                self.run_adb(["shell", "am", "crash", "com.android.systemui"])
                time.sleep(2.5)

                self.set_progress(82, "Step 7: Enabling Material UI blur & stroke...")
                self.log("> adb shell settings put system system_material_blur_enable 1")
                self.run_adb(["shell", "settings", "put", "system", "system_material_blur_enable", "1"])

                self.log("> adb shell settings put system system_material_stroke_enable 1")
                self.run_adb(["shell", "settings", "put", "system", "system_material_stroke_enable", "1"])

            # 5. Compile All Apps Present in the System
            if self.compile_apps_var.get():
                self.set_progress(86, "Compiling all apps present in the system...")
                self._compile_all_system_apps(self.compile_mode_var.get())

            # 6. Reboot Device
            if self.reboot_after_var.get():
                self.set_progress(98, "Rebooting device...")
                self.log("> adb reboot")
                self.run_adb(["reboot"])

            self.set_progress(100, "Z-Tweaks setup & optimization completed!")
            self.log("=== Z-TWEAKS ALL DONE ===")

        except Exception as exc:
            self.log(f"[ERROR] {exc}")
            self.set_progress(0, f"Error: {exc}")
        finally:
            self.is_running = False
            self.after(0, lambda: self.start_btn.configure(state="normal"))


if __name__ == "__main__":
    app = ZTweaksApp()
    app.mainloop()
