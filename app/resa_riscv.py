"""
RESA_RISCV - front panel for the RISC-V project.

The app does not assemble or simulate anything by itself.  It runs our two
C programs and shows what they produce:
    assembler.exe <program.asm> <program.mem>
    sim.exe <program.mem> <memout.txt> <regout.txt>
and it reads the report the board sends over USB (115200 8N1).

Screens: start, Assembler, Simulator, Compare with board.
"""
import os
import re
import subprocess
import sys
import tempfile
import tkinter as tk
from tkinter import ttk, filedialog, messagebox

import serial
from serial.tools import list_ports

APP = "RESA_RISCV"
WORK = tempfile.mkdtemp(prefix="resa_")          # scratch files for the tools
CODE_FONT = ("Consolas", 10)


def tool(name):
    """assembler.exe / sim.exe: next to this file, or inside the .exe."""
    base = getattr(sys, "_MEIPASS", os.path.dirname(os.path.abspath(__file__)))
    return os.path.join(base, name)


def run(args):
    """Run one of the C programs without a console window popping up."""
    flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    return subprocess.run(args, capture_output=True, text=True, creationflags=flags)


def simulate(mem_file):
    """Run sim.exe on a .mem file. Returns (result dict, error text)."""
    memout = os.path.join(WORK, "memout.txt")
    regout = os.path.join(WORK, "regout.txt")
    p = run([tool("sim.exe"), mem_file, memout, regout])
    if p.returncode not in (0, 2):
        return None, (p.stderr or p.stdout).strip() or "sim.exe exit code %d" % p.returncode

    # stdout: halted=1  instructions=207  predicted_rtl_cycles=997  final_PC=0x0D7  LED=0x0000600D ...
    out = p.stdout
    res = {
        "halted": re.search(r"halted=(\d)", out).group(1) == "1",
        "cycles": int(re.search(r"predicted_rtl_cycles=(\d+)", out).group(1)),
        "pc": int(re.search(r"final_PC=0x([0-9A-Fa-f]+)", out).group(1), 16),
        "led": int(re.search(r"LED=0x([0-9A-Fa-f]+)", out).group(1), 16),
        "regs": [],
        "mem": [],
    }
    with open(regout) as f:                     # "R0:  00000000"
        for line in f:
            res["regs"].append(int(line.split()[1], 16))
    with open(memout) as f:                     # one word per line, from address 0
        for addr, line in enumerate(f):
            word = int(line, 16)
            if word != 0:
                res["mem"].append((addr, word))
    return res, (p.stderr.strip() if p.stderr else "")


def code_box(parent, width, height, readonly=False):
    """A text box with a scroll bar."""
    frame = tk.Frame(parent)
    text = tk.Text(frame, width=width, height=height, font=CODE_FONT, wrap="none")
    bar = tk.Scrollbar(frame, command=text.yview)
    text.config(yscrollcommand=bar.set)
    bar.pack(side="right", fill="y")
    text.pack(side="left", fill="both", expand=True)
    if readonly:
        text.config(state="disabled")
    return frame, text


def set_text(text, content):
    """Replace everything in a (possibly read-only) text box."""
    old = text.cget("state")
    text.config(state="normal")
    text.delete("1.0", "end")
    text.insert("1.0", content)
    text.config(state=old)


# ----------------------------------------------------------------- start
class Start(tk.Frame):
    def __init__(self, app):
        super().__init__(app.root)
        tk.Label(self, text=APP, font=("Segoe UI", 18)).pack(pady=(40, 20))
        for label, screen in (("1. Assembler", "asm"),
                              ("2. Simulator", "sim"),
                              ("3. Compare with board", "cmp")):
            tk.Button(self, text=label, width=28, font=("Segoe UI", 11),
                      command=lambda s=screen: app.show(s)).pack(pady=6)


# ------------------------------------------------------------- assembler
class Assembler(tk.Frame):
    def __init__(self, app):
        super().__init__(app.root)
        self.mem_lines = []

        bar = tk.Frame(self)
        bar.pack(fill="x", padx=8, pady=6)
        tk.Button(bar, text="Back", command=lambda: app.show("start")).pack(side="left")
        tk.Button(bar, text="Open .asm", command=self.open).pack(side="left", padx=(12, 0))
        tk.Button(bar, text="Save .asm", command=self.save_asm).pack(side="left", padx=4)
        tk.Button(bar, text="Assemble", command=self.assemble).pack(side="left", padx=(12, 0))
        tk.Button(bar, text="Save .mem", command=self.save_mem).pack(side="left", padx=4)

        boxes = tk.Frame(self)
        boxes.pack(fill="both", expand=True, padx=8)
        left = tk.LabelFrame(boxes, text="Program (.asm)")
        left.pack(side="left", fill="both", expand=True)
        frame, self.src = code_box(left, 50, 25)
        frame.pack(fill="both", expand=True)
        right = tk.LabelFrame(boxes, text="Machine code (.mem)")
        right.pack(side="left", fill="both", expand=True, padx=(8, 0))
        frame, self.out = code_box(right, 42, 25, readonly=True)
        frame.pack(fill="both", expand=True)

        msg = tk.LabelFrame(self, text="Messages")
        msg.pack(fill="x", padx=8, pady=8)
        frame, self.msg = code_box(msg, 90, 4, readonly=True)
        frame.pack(fill="x")

    def open(self):
        path = filedialog.askopenfilename(filetypes=[("Assembly", "*.asm"), ("All files", "*.*")])
        if path:
            with open(path) as f:
                set_text(self.src, f.read())

    def save_asm(self):
        path = filedialog.asksaveasfilename(defaultextension=".asm",
                                            filetypes=[("Assembly", "*.asm")])
        if path:
            with open(path, "w") as f:
                f.write(self.src.get("1.0", "end-1c"))

    def assemble(self):
        asm = os.path.join(WORK, "program.asm")
        mem = os.path.join(WORK, "program.mem")
        with open(asm, "w") as f:
            f.write(self.src.get("1.0", "end-1c") + "\n")
        if os.path.exists(mem):
            os.remove(mem)

        p = run([tool("assembler.exe"), asm, mem])
        text = (p.stdout + p.stderr).strip()
        if p.returncode != 0 or not os.path.exists(mem):
            self.mem_lines = []
            set_text(self.out, "")
            set_text(self.msg, (text + "\n" if text else "") +
                     "The assembler stopped (exit code %d). Check the program." % p.returncode)
            return

        with open(mem) as f:
            self.mem_lines = [line.strip() for line in f if line.strip()]
        set_text(self.out, "\n".join("%4d  %s" % (i, w) for i, w in enumerate(self.mem_lines)))
        set_text(self.msg, (text + "\n" if text else "") +
                 "Done: %d words." % len(self.mem_lines))

    def save_mem(self):
        if not self.mem_lines:
            messagebox.showinfo(APP, "Assemble the program first.")
            return
        path = filedialog.asksaveasfilename(defaultextension=".mem",
                                            filetypes=[("Machine code", "*.mem")])
        if path:
            with open(path, "w") as f:
                f.write("\n".join(self.mem_lines) + "\n")


# ------------------------------------------------------------- simulator
class Simulator(tk.Frame):
    def __init__(self, app):
        super().__init__(app.root)
        self.mem_file = None

        bar = tk.Frame(self)
        bar.pack(fill="x", padx=8, pady=6)
        tk.Button(bar, text="Back", command=lambda: app.show("start")).pack(side="left")
        tk.Button(bar, text="Open .mem", command=self.open).pack(side="left", padx=(12, 0))
        tk.Button(bar, text="Run", command=self.run).pack(side="left", padx=4)
        self.file_label = tk.Label(bar, text="No file")
        self.file_label.pack(side="left", padx=12)

        self.summary = tk.Label(self, text="", font=("Segoe UI", 11), anchor="w")
        self.summary.pack(fill="x", padx=8)

        boxes = tk.Frame(self)
        boxes.pack(fill="both", expand=True, padx=8, pady=8)
        left = tk.LabelFrame(boxes, text="Registers")
        left.pack(side="left", fill="y")
        frame, self.regs = code_box(left, 18, 32, readonly=True)
        frame.pack(fill="y", expand=True)
        right = tk.LabelFrame(boxes, text="Memory (words that are not 0)")
        right.pack(side="left", fill="both", expand=True, padx=(8, 0))
        frame, self.mem = code_box(right, 30, 32, readonly=True)
        frame.pack(fill="both", expand=True)

        self.stderr = tk.Label(self, text="", fg="red", anchor="w", justify="left")
        self.stderr.pack(fill="x", padx=8, pady=(0, 6))

    def open(self):
        path = filedialog.askopenfilename(filetypes=[("Machine code", "*.mem"), ("All files", "*.*")])
        if path:
            self.mem_file = path
            self.file_label.config(text=os.path.basename(path))

    def run(self):
        if not self.mem_file:
            messagebox.showinfo(APP, "Open a .mem file first.")
            return
        res, err = simulate(self.mem_file)
        if res is None:
            self.stderr.config(text=err)
            return
        self.summary.config(text="LED: %04X     PC: %d     Halted: %s     Cycles: %d" % (
            res["led"] & 0xFFFF, res["pc"], "yes" if res["halted"] else "no", res["cycles"]))
        set_text(self.regs, "\n".join("R%-3d %08X" % (i, v) for i, v in enumerate(res["regs"])))
        set_text(self.mem, "\n".join("0x%03X  %08X" % (a, w) for a, w in res["mem"]))
        self.stderr.config(text=err)


# ---------------------------------------------------- compare with board
class Compare(tk.Frame):
    NAMES = ["LED", "PC"] + ["R%d" % i for i in range(32)]

    def __init__(self, app):
        super().__init__(app.root)
        self.app = app
        self.sim = None          # simulator values, same order as NAMES
        self.port = None         # the open serial port
        self.line = ""           # board text not yet ended by a newline
        self.report = None       # the board report being read

        bar = tk.Frame(self)
        bar.pack(fill="x", padx=8, pady=6)
        tk.Button(bar, text="Back", command=lambda: app.show("start")).pack(side="left")
        tk.Button(bar, text="Open .mem", command=self.open).pack(side="left", padx=(12, 0))
        tk.Label(bar, text="Port:").pack(side="left", padx=(16, 4))
        self.port_box = ttk.Combobox(bar, width=28, state="readonly",
                                     postcommand=self.list_ports)
        self.port_box.pack(side="left")
        self.connect_btn = tk.Button(bar, text="Connect", command=self.connect)
        self.connect_btn.pack(side="left", padx=4)
        self.file_label = tk.Label(bar, text="No file")
        self.file_label.pack(side="left", padx=12)

        body = tk.Frame(self)
        body.pack(fill="both", expand=True, padx=8)
        self.table = ttk.Treeview(body, columns=("sim", "board", "result"), height=34)
        self.table.heading("#0", text="Name")
        self.table.heading("sim", text="Simulator")
        self.table.heading("board", text="Board")
        self.table.heading("result", text="Result")
        self.table.column("#0", width=60)
        for col in ("sim", "board", "result"):
            self.table.column(col, width=100)
        self.table.tag_configure("same", foreground="green")
        self.table.tag_configure("different", foreground="red")
        for name in self.NAMES:
            self.table.insert("", "end", iid=name, text=name, values=("", "", ""))
        self.table.pack(side="left", fill="y")

        log = tk.LabelFrame(body, text="Text from the board")
        log.pack(side="left", fill="both", expand=True, padx=(8, 0))
        frame, self.log = code_box(log, 30, 20, readonly=True)
        self.log.config(bg="black", fg="#d0d0d0")      # like the PuTTY window
        frame.pack(fill="both", expand=True)

        self.summary = tk.Label(self, text="Open the .mem file of the program on the board, "
                                "then connect and press BTN1.", font=("Segoe UI", 11), anchor="w")
        self.summary.pack(fill="x", padx=8, pady=6)

    # --- simulator side
    def open(self):
        path = filedialog.askopenfilename(filetypes=[("Machine code", "*.mem"), ("All files", "*.*")])
        if not path:
            return
        res, err = simulate(path)
        if res is None:
            messagebox.showerror(APP, err)
            return
        self.file_label.config(text=os.path.basename(path))
        self.sim = [res["led"] & 0xFFFF, res["pc"]] + res["regs"]
        for name, value in zip(self.NAMES, self.sim):
            self.table.item(name, values=(self.fmt(name, value), "", ""), tags=())

    @staticmethod
    def fmt(name, value):
        return "%04X" % value if name == "LED" else "%08X" % value

    # --- board side
    def list_ports(self):
        self.port_box["values"] = ["%s  %s" % (p.device, p.description) for p in list_ports.comports()]

    def connect(self):
        if self.port:                                   # second press: disconnect
            self.port.close()
            self.port = None
            self.connect_btn.config(text="Connect")
            return
        choice = self.port_box.get()
        if not choice:
            messagebox.showinfo(APP, "Pick the board's port first.")
            return
        try:
            self.port = serial.Serial(choice.split()[0], 115200, timeout=0)
        except serial.SerialException as e:
            messagebox.showerror(APP, "Could not open the port (is PuTTY still open?)\n\n%s" % e)
            return
        self.connect_btn.config(text="Disconnect")
        self.poll()

    def poll(self):
        """Read what arrived, then check again in 100 ms."""
        if not self.port:
            return
        try:
            data = self.port.read(self.port.in_waiting or 1).decode("ascii", "replace")
        except serial.SerialException:
            self.connect()                              # board unplugged: close
            return
        if data:
            self.log.config(state="normal")
            self.log.insert("end", data.replace("\r", ""))
            self.log.see("end")
            self.log.config(state="disabled")
            for ch in data:
                if ch == "\n":
                    self.read_line(self.line.strip())
                    self.line = ""
                elif ch != "\r":
                    self.line += ch
        self.after(100, self.poll)

    def read_line(self, line):
        """A report is STATUS, LED, PC, R0..R31, one per line."""
        m = re.match(r".*STATUS: (\w+)$", line)
        if m:
            self.report = {"status": m.group(1), "values": []}
            return
        if self.report is None:
            return
        m = re.match(r"(LED|PC|R\d+):\s+([0-9a-fA-F]+)$", line)
        if not m:
            return
        self.report["values"].append(int(m.group(2), 16))
        if len(self.report["values"]) == len(self.NAMES):
            self.show_report(self.report)
            self.report = None

    def show_report(self, report):
        status, board = report["status"], report["values"]
        if status not in ("PASS", "FAIL"):              # READY / TIMEOUT / RUNNING
            for name, value in zip(self.NAMES, board):
                sim = self.table.item(name, "values")[0]
                self.table.item(name, values=(sim, self.fmt(name, value), ""), tags=())
            self.summary.config(text="Board status %s: the program has not finished, "
                                "nothing compared." % status)
            return
        if self.sim is None:
            self.summary.config(text="Board status %s. Open the .mem file to compare." % status)
            return
        diff = []
        for name, s, b in zip(self.NAMES, self.sim, board):
            result = "same" if s == b else "different"
            if result == "different":
                diff.append(name)
            self.table.item(name, values=(self.fmt(name, s), self.fmt(name, b), result),
                            tags=(result,))
        if diff:
            self.summary.config(text="Board status %s. Different: %s" % (status, ", ".join(diff)))
        else:
            self.summary.config(text="Board status %s. All %d values are the same."
                                % (status, len(self.NAMES)))


# ------------------------------------------------------------------- app
class App:
    def __init__(self):
        self.root = tk.Tk()
        self.root.title(APP)
        self.root.iconbitmap(tool("resa_riscv.ico"))
        self.root.geometry("900x810")
        self.screens = {"start": Start(self), "asm": Assembler(self),
                        "sim": Simulator(self), "cmp": Compare(self)}
        self.show("start")

    def show(self, name):
        for screen in self.screens.values():
            screen.pack_forget()
        self.screens[name].pack(fill="both", expand=True)


if __name__ == "__main__":
    App().root.mainloop()
