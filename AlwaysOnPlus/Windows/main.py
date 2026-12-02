"""AlwaysOn+ Windows companion for USB presence and local backup metadata."""
import queue
import subprocess
import threading
import tkinter as tk
import webbrowser
from pathlib import Path
from tkinter import filedialog, ttk

from backup import inspect_backup

APPLE_BACKUP = "https://support.apple.com/en-us/108967"
APPLE_DEVICES = "https://apps.microsoft.com/detail/9NP83LWLPZ9K"


def apple_usb_present() -> bool:
    script = (
        "$devices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop | "
        r"Where-Object { $_.InstanceId -like 'USB\VID_05AC*' }); "
        "[Console]::WriteLine($devices.Count)"
    )
    result = subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script],
        creationflags=subprocess.CREATE_NO_WINDOW,
        capture_output=True, check=True, text=True, timeout=20,
    )
    return int(result.stdout.strip()) > 0


class Window:
    def __init__(self, root: tk.Tk) -> None:
        self.root = root
        root.title("AlwaysOn+ for Windows")
        root.geometry("660x580")
        root.minsize(520, 460)
        panel = ttk.Frame(root, padding=24)
        panel.pack(fill="both", expand=True)
        ttk.Label(panel, text="AlwaysOn+", font=("Segoe UI", 26, "bold")).pack(anchor="w")
        ttk.Label(panel, text="USB and local backup diagnostics").pack(anchor="w", pady=(0, 20))

        actions = ttk.Frame(panel)
        actions.pack(fill="x")
        ttk.Button(actions, text="Check USB", command=self.check_usb).pack(side="left")
        ttk.Button(actions, text="Inspect backup folder", command=self.pick_backup).pack(side="left", padx=8)
        ttk.Button(actions, text="Get Apple Devices", command=lambda: webbrowser.open(APPLE_DEVICES)).pack(side="left")

        self.status = tk.StringVar(value="Connect your iPhone and use Apple Devices to pair or back up.")
        ttk.Label(panel, textvariable=self.status, wraplength=480).pack(fill="x", pady=(16, 8))
        self.progress = ttk.Progressbar(panel, mode="indeterminate")
        self.progress.pack(fill="x", pady=(0, 10))
        self.table = ttk.Treeview(panel, columns=("value",), selectmode="none")
        self.table.heading("#0", text="Backup metadata")
        self.table.heading("value", text="Value")
        self.table.column("#0", width=220)
        self.table.pack(fill="both", expand=True)

        ttk.Label(panel, text="Metadata describes the backup. It cannot verify current device state or recoverability.",
                  wraplength=480).pack(anchor="w", pady=8)
        ttk.Button(panel, text="Apple backup and restore guide",
                   command=lambda: webbrowser.open(APPLE_BACKUP)).pack(anchor="w")
        self.outbox = queue.SimpleQueue()
        self.busy = False

    def check_usb(self) -> None:
        self.run("Checking for Apple USB hardware…", apple_usb_present)

    def pick_backup(self) -> None:
        if self.busy:
            return
        folder = filedialog.askdirectory(title="Choose the backup folder containing Info.plist")
        if folder:
            self.table.delete(*self.table.get_children())
            self.run("Reading backup metadata…", lambda: inspect_backup(Path(folder)))

    def run(self, message, operation) -> None:
        if self.busy:
            return
        self.busy = True
        self.status.set(message)
        self.progress.start(12)

        def work():
            try:
                self.outbox.put(operation())
            except Exception as error:
                self.outbox.put(error)

        threading.Thread(target=work, daemon=True).start()
        self.root.after(100, self.poll)

    def poll(self) -> None:
        try:
            result = self.outbox.get_nowait()
        except queue.Empty:
            self.root.after(100, self.poll)
            return
        self.progress.stop()
        self.busy = False
        if isinstance(result, dict):
            for name, value in result.items():
                self.table.insert("", "end", text=name, values=(value,))
            self.status.set("Backup metadata read.")
        elif isinstance(result, bool):
            self.status.set("Apple USB hardware detected. Check pairing in Apple Devices."
                            if result else "No Apple USB hardware detected. Check the cable and connection.")
        elif isinstance(result, FileNotFoundError):
            self.status.set("Required file or system utility missing. For backup inspection, select the backup itself.")
        elif isinstance(result, subprocess.SubprocessError):
            self.status.set("Windows USB query failed or timed out. Check Device Manager and retry.")
        else:
            self.status.set(f"Inspection failed. {result}")


if __name__ == "__main__":
    window = tk.Tk()
    Window(window)
    window.mainloop()
