@echo off
REM = r"""
setlocal
chcp 65001 >nul 2>nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8:replace
title CHRONOFACE SQLITE PRODUCTION SERVER v7 - KEEP OPEN
echo Starting ChronoFace SQLite WAL Production Server v7...
netsh advfirewall firewall show rule name="ChronoFace_Lab_47291" >nul 2>nul
if errorlevel 1 (
  netsh advfirewall firewall add rule name="ChronoFace_Lab_47291" dir=in action=allow protocol=TCP localport=47291 profile=any >nul 2>nul
  netsh advfirewall firewall add rule name="ChronoFace_Lab_UDP_47292" dir=in action=allow protocol=UDP localport=47292 profile=any >nul 2>nul
  if errorlevel 1 (
    powershell -NoProfile -Command "try { Start-Process -FilePath 'cmd.exe' -ArgumentList '/c netsh advfirewall firewall add rule name=ChronoFace_Lab_47291 dir=in action=allow protocol=TCP localport=47291 profile=any ^& netsh advfirewall firewall add rule name=ChronoFace_Lab_UDP_47292 dir=in action=allow protocol=UDP localport=47292 profile=any' -Verb RunAs -Wait } catch {}" >nul 2>nul
  )
)
set PYBIN=
py -3 -c "import sys" >nul 2>nul && set PYBIN=py -3
if not defined PYBIN python -c "import sys; sys.exit(0 if sys.version_info[0]>=3 else 1)" >nul 2>nul && set PYBIN=python
if not defined PYBIN python3 -c "import sys; sys.exit(0 if sys.version_info[0]>=3 else 1)" >nul 2>nul && set PYBIN=python3
if not defined PYBIN (
  for /d %%D in ("%LOCALAPPDATA%\Programs\Python\Python3*") do (
    if exist "%%~fD\python.exe" set PYBIN="%%~fD\python.exe"
  )
)
if not defined PYBIN (
  echo [ERROR] Python 3 not found. Installing via winget...
  winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements
  pause
  exit /b 1
)
%PYBIN% -x "%~f0" %*
if errorlevel 1 pause
exit /b %errorlevel%
"""
import base64, collections, csv, hashlib, hmac, http.cookies, io, json, os, platform, re, secrets, shutil, signal, socket, sqlite3, subprocess, sys, threading, time, urllib.error, urllib.parse, urllib.request, webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

for _stream in (sys.stdout, sys.stderr):
    try:
        if hasattr(_stream, "reconfigure"): _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception: pass

PREFERRED_PORT = 47291
UDP_DISCOVERY_PORT = 47292
INDEX_PATH_HINT = base64.b64decode("QzpcVXNlcnNcU0NTTTExXERvd25sb2Fkc1xDUkFOT1xhdXRvLmh0bWw=").decode("utf-8", errors="replace").strip()

def resolve_index_html() -> Path:
    sdir = Path(__file__).resolve().parent
    if INDEX_PATH_HINT:
        sib = sdir / Path(INDEX_PATH_HINT).name
        if sib.is_file(): return sib.resolve()
    if (sdir / "index.html").is_file(): return (sdir / "index.html").resolve()
    if (sdir / "auto.html").is_file(): return (sdir / "auto.html").resolve()
    if INDEX_PATH_HINT and Path(INDEX_PATH_HINT).is_file(): return Path(INDEX_PATH_HINT).resolve()
    for hf in sorted(sdir.glob("*.html")):
        if not hf.name.startswith("chronoface_portable"): return hf.resolve()
    raise FileNotFoundError(f"Could not locate HTML beside launcher or at '{INDEX_PATH_HINT}'.")

INDEX_HTML_PATH = resolve_index_html()
BASE_DIR = INDEX_HTML_PATH.parent
VAULT_DIR = BASE_DIR / "ChronoFace_Vault_Data"
FRAMES_DIR = VAULT_DIR / "frames"
BACKUPS_DIR = VAULT_DIR / "backups"
PROFILES_DIR = VAULT_DIR / "profiles"
JOURNAL_DIR = VAULT_DIR / "journal"
for _d in (VAULT_DIR, FRAMES_DIR, BACKUPS_DIR): _d.mkdir(parents=True, exist_ok=True)

DB_PATH = VAULT_DIR / "vault.db"
DB_LOCK = threading.RLock()
FILE_LOCK = threading.Lock()
PEERS_LOCK = threading.Lock()
SSE_LOCK = threading.Lock()
SHUTDOWN_EVENT = threading.Event()
DB_CONN = None
LOCK_TTL_MS = 15000
DB_DIRTY_FOR_BACKUP = False
HAS_VAULT_DATA = False
_WAL_READY = False
SERVER_REF = None

def safe_eq(a, b) -> bool: return hmac.compare_digest(str(a or "").encode("utf-8"), str(b or "").encode("utf-8"))
def safe_json_loads(raw, default):
    if raw is None or raw == "": return default
    try: val = json.loads(raw); return val if val is not None else default
    except Exception: return default
def safe_int(val, default: int = 0) -> int:
    try: f = float(val); return default if (f != f or f == float("inf") or f == float("-inf")) else int(f)
    except Exception: return default
def safe_float(val, default: float = 0.0) -> float:
    try: f = float(val); return default if (f != f or f == float("inf") or f == float("-inf")) else f
    except Exception: return default
def safe_name(val: str) -> str: return re.sub(r"[^a-zA-Z0-9._-]", "_", str(val or "item")).lstrip(".") or "item"
def verify_child_path(parent: Path, child: Path) -> Path: rc = child.resolve(); rc.relative_to(parent.resolve()); return rc
def atomic_replace_retry(src_path: Path, target_path: Path) -> None:
    for attempt in range(8):
        try: os.replace(src_path, target_path); return
        except PermissionError:
            if attempt == 7:
                try: src_path.unlink(missing_ok=True)
                except Exception: pass
                raise
            time.sleep(0.03 * (2 ** attempt))
def atomic_write_bytes_retry(target: Path, data: bytes) -> None:
    tmp = target.with_name(f".{target.name}.{os.getpid()}.{threading.get_ident()}.tmp")
    try:
        with open(tmp, "wb") as f: f.write(data); f.flush(); os.fsync(f.fileno())
        atomic_replace_retry(tmp, target)
    except Exception:
        try: tmp.unlink(missing_ok=True)
        except Exception: pass
        raise
def load_json_file(path: Path, default):
    if not path.is_file(): return default
    try: val = json.loads(path.read_text(encoding="utf-8", errors="replace")); return val if isinstance(val, type(default)) else default
    except Exception: return default

NODE_FILE = VAULT_DIR / "node_identity.json"
NODE_INFO = load_json_file(NODE_FILE, {})
if not NODE_INFO.get("nodeId"):
    NODE_INFO = {"nodeId": "node_" + secrets.token_hex(6), "nodeName": platform.node() or "LabNode"}
    atomic_write_bytes_retry(NODE_FILE, json.dumps(NODE_INFO, indent=2).encode("utf-8"))

NODE_ID, NODE_NAME = str(NODE_INFO["nodeId"]), str(NODE_INFO.get("nodeName") or "LabNode")
AUTH_TOKEN = secrets.token_urlsafe(32)
COOKIE_SECRET = secrets.token_bytes(32)
LAN_PAIR_CODE = "".join(secrets.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(6))
ONE_TIME_MIGRATE_KEY = secrets.token_urlsafe(24)
PEERS_FILE, PEER_TOKENS_FILE = VAULT_DIR / "peers.json", VAULT_DIR / "peer_tokens.json"
PAIRED_PEERS, PEER_TOKENS_ISSUED = load_json_file(PEERS_FILE, {}), load_json_file(PEER_TOKENS_FILE, {})
DISCOVERED_PEERS, SSE_SUBSCRIBERS, BOUND_PORT = {}, [], PREFERRED_PORT

class QuietThreadingHTTPServer(ThreadingHTTPServer):
    daemon_threads, allow_reuse_address, request_queue_size = True, True, 256
    def handle_error(self, request, client_address):
        _, exc, _ = sys.exc_info()
        if isinstance(exc, (ConnectionAbortedError, ConnectionResetError, BrokenPipeError, TimeoutError, OSError)): return
        super().handle_error(request, client_address)

def get_db_locked():
    global DB_CONN
    if DB_CONN is None:
        DB_CONN = sqlite3.connect(str(DB_PATH), timeout=30.0, isolation_level=None, check_same_thread=False)
        DB_CONN.row_factory = sqlite3.Row
        DB_CONN.execute("PRAGMA busy_timeout=15000;")
        DB_CONN.execute("PRAGMA synchronous=FULL;")
        DB_CONN.execute("PRAGMA foreign_keys=ON;")
        DB_CONN.execute("PRAGMA wal_autocheckpoint=0;")
    return DB_CONN

def close_db():
    global DB_CONN
    with DB_LOCK:
        if DB_CONN is not None:
            try: DB_CONN.close()
            except Exception: pass
            DB_CONN = None

def db_read(fn):
    with DB_LOCK:
        return fn(get_db_locked())

def db_write(fn):
    global DB_DIRTY_FOR_BACKUP
    with DB_LOCK:
        conn = get_db_locked()
        if conn.in_transaction:
            try: conn.execute("ROLLBACK;")
            except Exception: pass
        conn.execute("BEGIN IMMEDIATE;")
        try:
            res = fn(conn)
            if conn.in_transaction: conn.execute("COMMIT;")
            DB_DIRTY_FOR_BACKUP = True
            return res
        except Exception:
            if conn.in_transaction:
                try: conn.execute("ROLLBACK;")
                except Exception: pass
            raise

def ensure_db_integrity_and_wal():
    global _WAL_READY, DB_CONN
    with DB_LOCK:
        if _WAL_READY: return
        if DB_PATH.is_file() and DB_PATH.stat().st_size > 0:
            try:
                chk = sqlite3.connect(str(DB_PATH), timeout=15.0); chk.execute("PRAGMA busy_timeout=15000;")
                res = chk.execute("PRAGMA quick_check(1);").fetchone(); chk.close()
                if not res or str(res[0]).lower() != "ok": raise sqlite3.DatabaseError(f"quick_check returned {res}")
            except Exception as exc:
                ts = int(time.time()); print(f"[RECOVERY] WARNING: vault.db failed integrity check ({exc})!")
                try: shutil.copy2(DB_PATH, BACKUPS_DIR / f"vault_corrupt_{ts}.db")
                except Exception: pass
                close_db()
                for bp in sorted(BACKUPS_DIR.glob("vault_hot_backup_*.db"), key=lambda p: p.stat().st_mtime, reverse=True):
                    try:
                        bc = sqlite3.connect(str(bp), timeout=10.0); br = bc.execute("PRAGMA quick_check(1);").fetchone(); bc.close()
                        if br and str(br[0]).lower() == "ok":
                            for suffix in ("-wal", "-shm"):
                                aux = Path(str(DB_PATH) + suffix)
                                if aux.is_file():
                                    try: shutil.copy2(aux, BACKUPS_DIR / f"vault_corrupt_{ts}.db{suffix}"); aux.unlink()
                                    except Exception: pass
                            shutil.copy2(bp, DB_PATH); print(f"[RECOVERY] Restored vault.db from {bp.name}"); break
                    except Exception: continue
        conn = get_db_locked()
        for attempt in range(5):
            try: conn.execute("PRAGMA journal_mode=WAL;"); break
            except sqlite3.OperationalError:
                if attempt == 4: raise
                time.sleep(0.2 * (attempt + 1))
        _WAL_READY = True

def init_sqlite_schema():
    global HAS_VAULT_DATA
    ensure_db_integrity_and_wal()
    ddl = [
        """CREATE TABLE IF NOT EXISTS profiles (
          profile_id TEXT PRIMARY KEY, profile_name TEXT NOT NULL, owner_node_id TEXT NOT NULL, owner_node_name TEXT NOT NULL,
          active_step INTEGER NOT NULL DEFAULT 1, current_slide_idx INTEGER NOT NULL DEFAULT 0, scroll_y INTEGER NOT NULL DEFAULT 0,
          batch_counter INTEGER NOT NULL DEFAULT 1, settings_json TEXT NOT NULL, inferred_birth_year REAL,
          sorted_ids_json TEXT NOT NULL DEFAULT '[]', diagnostics_json TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
          updated_at_ms INTEGER NOT NULL, profile_rev INTEGER NOT NULL DEFAULT 0, nav_updated_at_ms INTEGER NOT NULL DEFAULT 0,
          settings_updated_at_ms INTEGER NOT NULL DEFAULT 0, pairwise_reset_at_ms INTEGER NOT NULL DEFAULT 0,
          cleared_at_ms INTEGER NOT NULL DEFAULT 0, deleted_photo_ids_json TEXT NOT NULL DEFAULT '{}', manual_order_locked INTEGER NOT NULL DEFAULT 0
        )""",
        """CREATE TABLE IF NOT EXISTS photos (
          profile_id TEXT NOT NULL, photo_id TEXT NOT NULL, seq_idx INTEGER NOT NULL, vault_key TEXT NOT NULL,
          batch_label TEXT NOT NULL DEFAULT 'Initial corpus', filename TEXT NOT NULL, rel_path TEXT NOT NULL,
          file_size INTEGER NOT NULL DEFAULT 0, last_modified INTEGER NOT NULL DEFAULT 0, fast_sig TEXT, exif_date_str TEXT,
          cached_in_vault INTEGER NOT NULL DEFAULT 0, crop_json TEXT NOT NULL, rotation INTEGER NOT NULL DEFAULT 0,
          status TEXT NOT NULL DEFAULT 'pending', psych_json TEXT NOT NULL, descriptor_json TEXT,
          luma_mean REAL NOT NULL DEFAULT 128.0, luma_std REAL NOT NULL DEFAULT 40.0, computed_json TEXT NOT NULL,
          updated_by TEXT DEFAULT '', updated_at_ms INTEGER NOT NULL DEFAULT 0, rev INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY (profile_id, photo_id), FOREIGN KEY (profile_id) REFERENCES profiles(profile_id) ON DELETE CASCADE
        )""",
        "CREATE INDEX IF NOT EXISTS idx_photos_seq ON photos(profile_id, seq_idx)",
        """CREATE TABLE IF NOT EXISTS pairwise_votes (
          vote_id INTEGER PRIMARY KEY AUTOINCREMENT, profile_id TEXT NOT NULL, a_id TEXT NOT NULL, b_id TEXT NOT NULL,
          earlier_id TEXT NOT NULL, ts_ms INTEGER NOT NULL, created_by TEXT DEFAULT '',
          FOREIGN KEY (profile_id) REFERENCES profiles(profile_id) ON DELETE CASCADE
        )""",
        """CREATE TABLE IF NOT EXISTS profile_locks (
          profile_id TEXT PRIMARY KEY, client_id TEXT NOT NULL, client_label TEXT NOT NULL,
          ip TEXT NOT NULL, acquired_ms INTEGER NOT NULL, last_beat_ms INTEGER NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS audit_log (
          audit_id INTEGER PRIMARY KEY AUTOINCREMENT, ts_ms INTEGER NOT NULL, profile_id TEXT NOT NULL,
          photo_id TEXT, client_id TEXT, client_label TEXT, action_type TEXT NOT NULL, payload_json TEXT NOT NULL
        )""",
        "CREATE TABLE IF NOT EXISTS kv_meta (k TEXT PRIMARY KEY, v TEXT NOT NULL)"
    ]
    def _setup(conn):
        for stmt in ddl: conn.execute(stmt)
        p_cols = {r[1] for r in conn.execute("PRAGMA table_info(profiles)").fetchall()}
        for col, spec in (
            ("profile_rev", "INTEGER NOT NULL DEFAULT 0"), ("nav_updated_at_ms", "INTEGER NOT NULL DEFAULT 0"),
            ("settings_updated_at_ms", "INTEGER NOT NULL DEFAULT 0"), ("pairwise_reset_at_ms", "INTEGER NOT NULL DEFAULT 0"),
            ("cleared_at_ms", "INTEGER NOT NULL DEFAULT 0"), ("deleted_photo_ids_json", "TEXT NOT NULL DEFAULT '{}'"),
            ("manual_order_locked", "INTEGER NOT NULL DEFAULT 0")
        ):
            if col not in p_cols: conn.execute(f"ALTER TABLE profiles ADD COLUMN {col} {spec}")
        ph_cols = {r[1] for r in conn.execute("PRAGMA table_info(photos)").fetchall()}
        if "rev" not in ph_cols: conn.execute("ALTER TABLE photos ADD COLUMN rev INTEGER NOT NULL DEFAULT 0")
    db_write(_setup)
    HAS_VAULT_DATA = db_read(lambda c: c.execute("SELECT COUNT(*) FROM profiles").fetchone()[0] > 0)

def ensure_profile_row_tx(conn, pid: str, now_ms: int):
    global HAS_VAULT_DATA
    if conn.execute("SELECT 1 FROM profiles WHERE profile_id=?", (pid,)).fetchone(): return
    now_iso = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now_ms / 1000.0))
    conn.execute("INSERT OR IGNORE INTO profiles (profile_id, profile_name, owner_node_id, owner_node_name, settings_json, created_at, updated_at, updated_at_ms) VALUES (?,?,?,?,?,?,?,?)",
                 (pid, "Primary Subject" if pid == "default" else pid, NODE_ID, NODE_NAME, "{}", now_iso, now_iso, now_ms))
    HAS_VAULT_DATA = True

def broadcast_sse(event_type: str, payload: dict):
    msg = f"event: {event_type}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n".encode("utf-8")
    with SSE_LOCK:
        for q in list(SSE_SUBSCRIBERS):
            try: q.append(msg)
            except Exception:
                try: SSE_SUBSCRIBERS.remove(q)
                except ValueError: pass

def upsert_pairwise_tx(conn, pid: str, a_id: str, b_id: str, earlier_id: str, ts_ms: int, actor: str):
    u1, u2 = (a_id, b_id) if a_id < b_id else (b_id, a_id)
    ex = conn.execute("SELECT vote_id, ts_ms FROM pairwise_votes WHERE profile_id=? AND ((a_id=? AND b_id=?) OR (a_id=? AND b_id=?))", (pid, u1, u2, u2, u1)).fetchall()
    if ex:
        if max(safe_int(r["ts_ms"], 0) for r in ex) > ts_ms: return
        for r in ex: conn.execute("DELETE FROM pairwise_votes WHERE vote_id=?", (r["vote_id"],))
    conn.execute("INSERT INTO pairwise_votes (profile_id, a_id, b_id, earlier_id, ts_ms, created_by) VALUES (?,?,?,?,?,?)", (pid, u1, u2, earlier_id, ts_ms, actor))

def upsert_full_profile_tx(conn, pid: str, prof: dict, active_pid: str = None, actor: str = "", force_replace: bool = False):
    global HAS_VAULT_DATA
    now_ms = safe_int(prof.get("updatedAtMs"), int(time.time() * 1000))
    now_iso = str(prof.get("updatedAt") or time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now_ms / 1000.0)))
    in_nav_ms, in_set_ms = safe_int(prof.get("navUpdatedAtMs"), 0), safe_int(prof.get("settingsUpdatedAtMs"), 0)
    in_pw_reset, in_cleared = safe_int(prof.get("pairwiseResetAtMs"), 0), safe_int(prof.get("clearedAtMs"), 0)
    in_rev, in_del = max(0, safe_int(prof.get("profileRev"), 0)), (prof.get("deletedPhotoIds") if isinstance(prof.get("deletedPhotoIds"), dict) else {})
    in_manual_lock = 1 if prof.get("manualOrderLocked") else 0

    existing_prof = conn.execute("SELECT * FROM profiles WHERE profile_id=?", (pid,)).fetchone()
    if existing_prof and not force_replace:
        if safe_int(existing_prof["nav_updated_at_ms"], 0) > in_nav_ms:
            act_step, slide_idx, scroll_y, nav_ms = existing_prof["active_step"], existing_prof["current_slide_idx"], existing_prof["scroll_y"], existing_prof["nav_updated_at_ms"]
        else:
            act_step, slide_idx, scroll_y, nav_ms = max(1, min(5, safe_int(prof.get("activeStep"), 1))), max(0, safe_int(prof.get("currentSlideIdx"), 0)), max(0, safe_int(prof.get("scrollY"), 0)), in_nav_ms
        if safe_int(existing_prof["settings_updated_at_ms"], 0) > in_set_ms:
            settings_json, set_ms = existing_prof["settings_json"], existing_prof["settings_updated_at_ms"]
        else:
            settings_json, set_ms = json.dumps(prof.get("settings") if isinstance(prof.get("settings"), dict) else {}), in_set_ms
        pw_reset_ms, cleared_ms = max(safe_int(existing_prof["pairwise_reset_at_ms"], 0), in_pw_reset), max(safe_int(existing_prof["cleared_at_ms"], 0), in_cleared)
        merged_del = safe_json_loads(existing_prof["deleted_photo_ids_json"], {})
        for dk, dts in in_del.items(): merged_del[str(dk)] = max(safe_int(merged_del.get(str(dk)), 0), safe_int(dts, 0))
        prof_rev = max(safe_int(existing_prof["profile_rev"], 0), in_rev)
    else:
        act_step, slide_idx, scroll_y, nav_ms = max(1, min(5, safe_int(prof.get("activeStep"), 1))), max(0, safe_int(prof.get("currentSlideIdx"), 0)), max(0, safe_int(prof.get("scrollY"), 0)), in_nav_ms
        settings_json, set_ms = json.dumps(prof.get("settings") if isinstance(prof.get("settings"), dict) else {}), in_set_ms
        pw_reset_ms, cleared_ms, merged_del, prof_rev = in_pw_reset, in_cleared, in_del, in_rev

    iby = prof.get("inferredBirthYear")
    iby_val = safe_float(iby, None) if iby is not None and iby != "" else None
    conn.execute("""
        INSERT INTO profiles (profile_id, profile_name, owner_node_id, owner_node_name, active_step, current_slide_idx,
          scroll_y, batch_counter, settings_json, inferred_birth_year, sorted_ids_json, diagnostics_json, created_at, updated_at, updated_at_ms,
          profile_rev, nav_updated_at_ms, settings_updated_at_ms, pairwise_reset_at_ms, cleared_at_ms, deleted_photo_ids_json, manual_order_locked)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(profile_id) DO UPDATE SET
          profile_name=excluded.profile_name, active_step=excluded.active_step, current_slide_idx=excluded.current_slide_idx,
          scroll_y=excluded.scroll_y, batch_counter=MAX(profiles.batch_counter, excluded.batch_counter), settings_json=excluded.settings_json,
          inferred_birth_year=excluded.inferred_birth_year, sorted_ids_json=excluded.sorted_ids_json,
          diagnostics_json=excluded.diagnostics_json, updated_at=excluded.updated_at, updated_at_ms=MAX(profiles.updated_at_ms, excluded.updated_at_ms),
          profile_rev=excluded.profile_rev, nav_updated_at_ms=excluded.nav_updated_at_ms, settings_updated_at_ms=excluded.settings_updated_at_ms,
          pairwise_reset_at_ms=excluded.pairwise_reset_at_ms, cleared_at_ms=excluded.cleared_at_ms, deleted_photo_ids_json=excluded.deleted_photo_ids_json,
          manual_order_locked=excluded.manual_order_locked
    """, (pid, str(prof.get("profileName") or "Subject")[:120], str(prof.get("ownerNodeId") or NODE_ID), str(prof.get("ownerNodeName") or NODE_NAME),
          act_step, slide_idx, scroll_y, max(1, safe_int(prof.get("batchCounter"), 1)), settings_json, iby_val,
          json.dumps(prof.get("sortedIds") if isinstance(prof.get("sortedIds"), list) else []),
          json.dumps(prof.get("diagnostics")) if prof.get("diagnostics") is not None else None,
          now_iso, now_iso, now_ms, prof_rev, nav_ms, set_ms, pw_reset_ms, cleared_ms, json.dumps(merged_del), in_manual_lock))

    raw_photos = [p for p in (prof.get("photos") or []) if isinstance(p, dict) and p.get("id")]
    existing_map = {r["photo_id"]: r for r in conn.execute("SELECT * FROM photos WHERE profile_id=?", (pid,)).fetchall()}
    seen_ids = set()
    if force_replace:
        keep = {str(p["id"])[:64] for p in raw_photos}
        for del_id in set(existing_map.keys()) - keep: conn.execute("DELETE FROM photos WHERE profile_id=? AND photo_id=?", (pid, del_id))
    else:
        for del_id, dts in merged_del.items():
            er = existing_map.get(del_id)
            if er and safe_int(dts, 0) > safe_int(er["updated_at_ms"], 0): conn.execute("DELETE FROM photos WHERE profile_id=? AND photo_id=?", (pid, del_id)); existing_map.pop(del_id, None)

    for i, p in enumerate(raw_photos):
        ph_id = str(p["id"])[:64]
        if ph_id in seen_ids: continue
        seen_ids.add(ph_id)
        in_ph_ms, in_ph_rev = safe_int(p.get("updatedAtMs"), 0), max(0, safe_int(p.get("rev"), 0))
        er, vk = existing_map.get(ph_id), str(p.get("vaultKey") or (ph_id if pid == "default" else f"{pid}::{ph_id}"))
        cached = 1 if (p.get("cachedInVault") or (FRAMES_DIR / f"{safe_name(vk)}.jpg").is_file() or (pid == "default" and (FRAMES_DIR / f"{safe_name(ph_id)}.jpg").is_file())) else 0
        if er and not force_replace:
            e_ms, e_rev = safe_int(er["updated_at_ms"], 0), safe_int(er["rev"], 0)
            if e_ms > in_ph_ms or (e_ms == in_ph_ms and e_rev > in_ph_rev):
                conn.execute("UPDATE photos SET seq_idx=?, cached_in_vault=MAX(cached_in_vault, ?), fast_sig=COALESCE(fast_sig, ?), exif_date_str=COALESCE(exif_date_str, ?), descriptor_json=COALESCE(descriptor_json, ?) WHERE profile_id=? AND photo_id=?",
                             (i, cached, p.get("fastSig"), p.get("exifDateStr"), json.dumps(p.get("descriptor")) if isinstance(p.get("descriptor"), list) else None, pid, ph_id))
                continue
        status = p.get("status") if p.get("status") in ("pending", "answered", "excluded") else "pending"
        conn.execute("""
            INSERT INTO photos (profile_id, photo_id, seq_idx, vault_key, batch_label, filename, rel_path, file_size, last_modified,
              fast_sig, exif_date_str, cached_in_vault, crop_json, rotation, status, psych_json, descriptor_json, luma_mean, luma_std, computed_json, updated_by, updated_at_ms, rev)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(profile_id, photo_id) DO UPDATE SET
              seq_idx=excluded.seq_idx, vault_key=excluded.vault_key, batch_label=excluded.batch_label, filename=excluded.filename,
              rel_path=excluded.rel_path, file_size=excluded.file_size, fast_sig=COALESCE(excluded.fast_sig, photos.fast_sig),
              exif_date_str=COALESCE(excluded.exif_date_str, photos.exif_date_str), cached_in_vault=MAX(photos.cached_in_vault, excluded.cached_in_vault),
              crop_json=excluded.crop_json, rotation=excluded.rotation, status=excluded.status, psych_json=excluded.psych_json,
              descriptor_json=COALESCE(excluded.descriptor_json, photos.descriptor_json), luma_mean=excluded.luma_mean, luma_std=excluded.luma_std,
              computed_json=excluded.computed_json, updated_by=excluded.updated_by, updated_at_ms=excluded.updated_at_ms, rev=excluded.rev
        """, (pid, ph_id, i, vk, str(p.get("batchLabel") or "Initial corpus"), str(p.get("filename") or "img.jpg"), str(p.get("relPath") or "img.jpg"),
              max(0, safe_int(p.get("size"), 0)), max(0, safe_int(p.get("lastModified"), 0)),
              str(p["fastSig"]) if p.get("fastSig") is not None else None, str(p["exifDateStr"]) if p.get("exifDateStr") is not None else None, cached,
              json.dumps(p.get("crop") if isinstance(p.get("crop"), dict) else {"x":0.18,"y":0.10,"w":0.64,"h":0.64}),
              safe_int(p.get("rotation"), 0) % 360, status, json.dumps(p.get("psych") if isinstance(p.get("psych"), dict) else {}),
              json.dumps(p.get("descriptor")) if isinstance(p.get("descriptor"), list) else None,
              safe_float(p.get("lumaMean"), 128.0), safe_float(p.get("lumaStd"), 40.0),
              json.dumps(p.get("computed") if isinstance(p.get("computed"), dict) else {}), str(p.get("updatedBy") or actor), in_ph_ms, in_ph_rev))

    if force_replace: conn.execute("DELETE FROM pairwise_votes WHERE profile_id=?", (pid,))
    elif pw_reset_ms > 0: conn.execute("DELETE FROM pairwise_votes WHERE profile_id=? AND ts_ms <= ?", (pid, pw_reset_ms))
    for pw in prof.get("pairwise") or []:
        if not isinstance(pw, dict) or not (pw.get("aId") and pw.get("bId") and pw.get("earlierId")): continue
        ts = safe_int(pw.get("ts"), now_ms)
        if pw_reset_ms > 0 and ts <= pw_reset_ms: continue
        upsert_pairwise_tx(conn, pid, str(pw["aId"]), str(pw["bId"]), str(pw["earlierId"]), ts, actor)

    if active_pid: conn.execute("INSERT INTO kv_meta (k, v) VALUES ('active_profile_id', ?) ON CONFLICT(k) DO UPDATE SET v=excluded.v", (str(active_pid),))
    HAS_VAULT_DATA = True

def apply_journal_event_tx(conn, ev: dict, cid: str, clab: str):
    if not isinstance(ev, dict): return
    pid, et, now_ms = str(ev.get("profileId") or "default"), str(ev.get("type") or "event"), safe_int(ev.get("tsMs"), int(time.time() * 1000))
    if et == "field_update" and ev.get("photoId"):
        ph_id, in_rev = str(ev["photoId"]), max(0, safe_int(ev.get("rev"), 0))
        row = conn.execute("SELECT psych_json, crop_json, rotation, status, updated_at_ms, rev FROM photos WHERE profile_id=? AND photo_id=?", (pid, ph_id)).fetchone()
        if row:
            e_ms, e_rev = safe_int(row["updated_at_ms"], 0), safe_int(row["rev"], 0)
            if now_ms > e_ms or (now_ms == e_ms and in_rev >= e_rev):
                ps = safe_json_loads(row["psych_json"], {})
                if isinstance(ev.get("psych"), dict): ps.update(ev["psych"])
                cr = ev["crop"] if isinstance(ev.get("crop"), dict) else safe_json_loads(row["crop_json"], {"x":0.18,"y":0.10,"w":0.64,"h":0.64})
                rot = safe_int(ev["rotation"], row["rotation"]) % 360 if "rotation" in ev else row["rotation"]
                st = ev["status"] if ev.get("status") in ("pending", "answered", "excluded") else row["status"]
                conn.execute("UPDATE photos SET psych_json=?, crop_json=?, rotation=?, status=?, updated_by=?, updated_at_ms=?, rev=? WHERE profile_id=? AND photo_id=?",
                             (json.dumps(ps), json.dumps(cr), rot, st, clab, now_ms, max(e_rev, in_rev), pid, ph_id))
                conn.execute("UPDATE profiles SET updated_at_ms=MAX(updated_at_ms, ?), profile_rev=profile_rev+1 WHERE profile_id=?", (now_ms, pid))
    elif et == "slide_nav":
        ensure_profile_row_tx(conn, pid, now_ms); nav_ms = safe_int(ev.get("navUpdatedAtMs"), now_ms)
        pr_row = conn.execute("SELECT nav_updated_at_ms FROM profiles WHERE profile_id=?", (pid,)).fetchone()
        if pr_row and nav_ms >= safe_int(pr_row["nav_updated_at_ms"], 0):
            conn.execute("UPDATE profiles SET active_step=COALESCE(?, active_step), current_slide_idx=COALESCE(?, current_slide_idx), scroll_y=COALESCE(?, scroll_y), nav_updated_at_ms=?, updated_at_ms=MAX(updated_at_ms, ?) WHERE profile_id=?",
                         (ev.get("activeStep"), ev.get("currentSlideIdx"), ev.get("scrollY"), nav_ms, now_ms, pid))
    elif et == "settings_update" and isinstance(ev.get("settings"), dict):
        ensure_profile_row_tx(conn, pid, now_ms); set_ms = safe_int(ev.get("settingsUpdatedAtMs"), now_ms)
        pr_row = conn.execute("SELECT settings_updated_at_ms FROM profiles WHERE profile_id=?", (pid,)).fetchone()
        if pr_row and set_ms >= safe_int(pr_row["settings_updated_at_ms"], 0):
            conn.execute("UPDATE profiles SET settings_json=?, settings_updated_at_ms=?, updated_at_ms=MAX(updated_at_ms, ?) WHERE profile_id=?",
                         (json.dumps(ev["settings"]), set_ms, now_ms, pid))
    elif et == "profile_rename" and ev.get("profileName"):
        ensure_profile_row_tx(conn, pid, now_ms)
        conn.execute("UPDATE profiles SET profile_name=?, updated_at_ms=MAX(updated_at_ms, ?) WHERE profile_id=?", (str(ev["profileName"])[:120], now_ms, pid))
    elif et == "pairwise_vote" and isinstance(ev.get("vote"), dict):
        v = ev["vote"]
        if v.get("aId") and v.get("bId") and v.get("earlierId") and conn.execute("SELECT 1 FROM profiles WHERE profile_id=?", (pid,)).fetchone():
            upsert_pairwise_tx(conn, pid, str(v["aId"]), str(v["bId"]), str(v["earlierId"]), now_ms, clab)
    elif et == "pairwise_reset":
        ensure_profile_row_tx(conn, pid, now_ms)
        conn.execute("DELETE FROM pairwise_votes WHERE profile_id=?", (pid,))
        conn.execute("UPDATE profiles SET pairwise_reset_at_ms=MAX(pairwise_reset_at_ms, ?), updated_at_ms=MAX(updated_at_ms, ?) WHERE profile_id=?", (now_ms, now_ms, pid))
    conn.execute("INSERT INTO audit_log (ts_ms, profile_id, photo_id, client_id, client_label, action_type, payload_json) VALUES (?,?,?,?,?,?,?)",
                 (now_ms, pid, str(ev["photoId"]) if ev.get("photoId") else None, cid, clab, et, json.dumps(ev, ensure_ascii=False)))

def build_profile_dict(conn, pid: str):
    r = conn.execute("SELECT * FROM profiles WHERE profile_id=?", (pid,)).fetchone()
    if not r: return None
    photos = []
    for pr in conn.execute("SELECT * FROM photos WHERE profile_id=? ORDER BY seq_idx ASC", (pid,)).fetchall():
        vk = pr["vault_key"]
        cached = bool(pr["cached_in_vault"] or (FRAMES_DIR / f"{safe_name(vk)}.jpg").is_file() or (pid == "default" and (FRAMES_DIR / f"{safe_name(pr['photo_id'])}.jpg").is_file()))
        photos.append({
            "id": pr["photo_id"], "idx": pr["seq_idx"], "vaultKey": vk, "batchLabel": pr["batch_label"],
            "filename": pr["filename"], "relPath": pr["rel_path"], "size": pr["file_size"], "lastModified": pr["last_modified"],
            "fastSig": pr["fast_sig"], "exifDateStr": pr["exif_date_str"], "cachedInVault": cached,
            "crop": safe_json_loads(pr["crop_json"], {"x":0.18,"y":0.10,"w":0.64,"h":0.64}),
            "rotation": pr["rotation"], "status": pr["status"], "psych": safe_json_loads(pr["psych_json"], {}),
            "descriptor": safe_json_loads(pr["descriptor_json"], None) if pr["descriptor_json"] else None,
            "lumaMean": pr["luma_mean"], "lumaStd": pr["luma_std"], "computed": safe_json_loads(pr["computed_json"], {}),
            "updatedBy": pr["updated_by"] or "", "updatedAtMs": pr["updated_at_ms"] or 0, "rev": pr["rev"] or 0
        })
    votes = [{"aId": vr["a_id"], "bId": vr["b_id"], "earlierId": vr["earlier_id"], "ts": vr["ts_ms"]}
             for vr in conn.execute("SELECT * FROM pairwise_votes WHERE profile_id=? ORDER BY vote_id ASC", (pid,)).fetchall()]
    return {
        "version": 6, "profileId": r["profile_id"], "profileName": r["profile_name"],
        "ownerNodeId": r["owner_node_id"], "ownerNodeName": r["owner_node_name"],
        "activeStep": r["active_step"], "currentSlideIdx": r["current_slide_idx"], "scrollY": r["scroll_y"],
        "batchCounter": r["batch_counter"], "settings": safe_json_loads(r["settings_json"], {}),
        "inferredBirthYear": r["inferred_birth_year"], "sortedIds": safe_json_loads(r["sorted_ids_json"], []),
        "diagnostics": safe_json_loads(r["diagnostics_json"], None) if r["diagnostics_json"] else None,
        "createdAt": r["created_at"], "updatedAt": r["updated_at"], "updatedAtMs": r["updated_at_ms"],
        "profileRev": r["profile_rev"] or 0, "navUpdatedAtMs": r["nav_updated_at_ms"] or 0,
        "settingsUpdatedAtMs": r["settings_updated_at_ms"] or 0, "pairwiseResetAtMs": r["pairwise_reset_at_ms"] or 0,
        "clearedAtMs": r["cleared_at_ms"] or 0, "deletedPhotoIds": safe_json_loads(r["deleted_photo_ids_json"], {}),
        "manualOrderLocked": bool(r["manual_order_locked"]), "photos": photos, "pairwise": votes
    }

def build_portfolio_index(conn):
    ap_row = conn.execute("SELECT v FROM kv_meta WHERE k='active_profile_id'").fetchone()
    rows = conn.execute("""
        SELECT p.profile_id, p.profile_name, p.owner_node_id, p.owner_node_name, p.created_at, p.updated_at,
               COUNT(ph.photo_id) AS photo_count, SUM(CASE WHEN ph.status='answered' THEN 1 ELSE 0 END) AS answered_count
        FROM profiles p LEFT JOIN photos ph ON p.profile_id = ph.profile_id
        GROUP BY p.profile_id ORDER BY p.created_at ASC
    """).fetchall()
    profs = [{"id": r["profile_id"], "name": r["profile_name"], "ownerNodeId": r["owner_node_id"], "ownerNodeName": r["owner_node_name"],
              "createdAt": r["created_at"], "updatedAt": r["updated_at"], "photoCount": r["photo_count"] or 0, "answeredCount": r["answered_count"] or 0} for r in rows]
    valid_ids = {p["id"] for p in profs}
    ap = ap_row["v"] if (ap_row and ap_row["v"] in valid_ids) else (profs[0]["id"] if profs else "default")
    return {"version": 6, "activeProfileId": ap, "profiles": profs}

def checkpoint_and_backup(truncate: bool = False):
    global DB_DIRTY_FOR_BACKUP
    with DB_LOCK:
        try:
            src = get_db_locked()
            try: src.execute(f"PRAGMA wal_checkpoint({'TRUNCATE' if truncate else 'PASSIVE'});")
            except Exception: pass
            if DB_DIRTY_FOR_BACKUP or truncate or not any(BACKUPS_DIR.glob("vault_hot_backup_*.db")):
                row = src.execute("SELECT v FROM kv_meta WHERE k='backup_slot'").fetchone()
                slot = (safe_int(row["v"], 0) + 1) % 3 if row else 0
                bpath, bpath_tmp = BACKUPS_DIR / f"vault_hot_backup_{slot}.db", BACKUPS_DIR / f".vault_hot_backup_{slot}.tmp.db"
                dst = sqlite3.connect(str(bpath_tmp), timeout=15.0)
                try: src.backup(dst)
                finally: dst.close()
                atomic_replace_retry(bpath_tmp, bpath)
                # Native-OS plain JSON emergency mirror alongside SQLite hot backups
                idx = build_portfolio_index(src)
                profs = {p["id"]: build_profile_dict(src, p["id"]) for p in idx["profiles"]}
                mirror_obj = {"format": "ChronoFaceNativeServerMirror", "version": 6, "exportedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "portfolioIndex": idx, "profiles": profs}
                atomic_write_bytes_retry(BACKUPS_DIR / "portfolio_emergency_mirror.json", json.dumps(mirror_obj, ensure_ascii=False).encode("utf-8"))
                src.execute("INSERT INTO kv_meta (k, v) VALUES ('backup_slot', ?) ON CONFLICT(k) DO UPDATE SET v=excluded.v", (str(slot),))
                DB_DIRTY_FOR_BACKUP = False
        except Exception as exc: print(f"[BACKUP] Warning: {exc}")

def migrate_legacy_json_to_sqlite():
    global HAS_VAULT_DATA
    if db_read(lambda c: c.execute("SELECT COUNT(*) FROM profiles").fetchone()[0] > 0): HAS_VAULT_DATA = True; return
    idx_file = VAULT_DIR / "portfolio_index.json"
    if not idx_file.is_file() and not PROFILES_DIR.is_dir(): return
    print("[MIGRATE] Importing prior JSON files into ACID SQLite WAL vault...")
    def _mig(c):
        idx_obj = load_json_file(idx_file, {"activeProfileId": "default", "profiles": [{"id": "default", "name": "Primary Subject"}]})
        ap = idx_obj.get("activeProfileId") or "default"
        for pr in idx_obj.get("profiles") or []:
            if not isinstance(pr, dict) or not pr.get("id"): continue
            pid = str(pr["id"]); pp = PROFILES_DIR / f"{safe_name(pid)}.json"
            if not pp.is_file(): continue
            try:
                prof = json.loads(pp.read_text(encoding="utf-8", errors="replace"))
                if isinstance(prof, dict): upsert_full_profile_tx(c, pid, prof, ap, "LegacyMigration", force_replace=True)
            except Exception as exc: print(f"[MIGRATE] Skipped {pp.name}: {exc}")
    db_write(_mig)
    HAS_VAULT_DATA = db_read(lambda c: c.execute("SELECT COUNT(*) FROM profiles").fetchone()[0] > 0)

def prune_and_get_lock(pid: str):
    now = int(time.time() * 1000)
    def _chk(conn):
        r = conn.execute("SELECT * FROM profile_locks WHERE profile_id=?", (pid,)).fetchone()
        if r and now - r["last_beat_ms"] > LOCK_TTL_MS:
            conn.execute("DELETE FROM profile_locks WHERE profile_id=? AND last_beat_ms < ?", (pid, now - LOCK_TTL_MS))
            return None, True
        return (dict(r) if r else None), False
    lk, expired = db_write(_chk) if db_read(lambda c: bool(c.execute("SELECT 1 FROM profile_locks WHERE profile_id=? AND last_beat_ms < ?", (pid, now - LOCK_TTL_MS)).fetchone())) else (db_read(lambda c: (dict(r) if (r := c.execute("SELECT * FROM profile_locks WHERE profile_id=?", (pid,)).fetchone()) else None)), False)
    if expired: broadcast_sse("lock_changed", {"profileId": pid, "locked": False})
    return lk

def check_lock_tx(conn, pid: str, client_id: str):
    now = int(time.time() * 1000)
    conn.execute("DELETE FROM profile_locks WHERE last_beat_ms < ?", (now - LOCK_TTL_MS,))
    r = conn.execute("SELECT * FROM profile_locks WHERE profile_id=?", (pid,)).fetchone()
    if r is None: return True, None
    if client_id and safe_eq(r["client_id"], client_id):
        conn.execute("UPDATE profile_locks SET last_beat_ms=? WHERE profile_id=?", (now, pid))
        return True, {"profileId": pid, "clientId": r["client_id"], "clientLabel": r["client_label"], "ip": r["ip"], "acquiredMs": r["acquired_ms"], "lastBeatMs": now}
    return False, {"profileId": pid, "clientId": r["client_id"], "clientLabel": r["client_label"], "ip": r["ip"], "acquiredMs": r["acquired_ms"], "lastBeatMs": r["last_beat_ms"]}

def get_lan_ips():
    primary = None
    for probe in ("10.255.255.255", "192.0.2.1", "8.8.8.8"):
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.connect((probe, 80)); cand = s.getsockname()[0]; s.close()
            if cand and not cand.startswith("127."): primary = cand; break
        except Exception: pass
    all_ips = {primary} if primary else set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = info[4][0]
            if not ip.startswith("127.") and not ip.startswith("169.254."): all_ips.add(ip)
    except Exception: pass
    return sorted(all_ips, key=lambda ip: (0 if ip == primary else (1 if ip.startswith(("192.168.", "10.")) else 2), ip))

def sign_lan_cookie(val: str) -> str: return f"{val}.{hmac.new(COOKIE_SECRET, val.encode('utf-8'), hashlib.sha256).hexdigest()}"
def verify_lan_cookie(hdr: str) -> bool:
    if not hdr: return False
    c = http.cookies.SimpleCookie()
    try:
        c.load(hdr)
        if "cf_lan_auth" not in c: return False
        val, sig = c["cf_lan_auth"].value.rsplit(".", 1)
        return safe_eq(sig, hmac.new(COOKIE_SECRET, val.encode("utf-8"), hashlib.sha256).hexdigest())
    except Exception: return False

class BridgeHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def setup(self): super().setup(); self.request.settimeout(30.0)
    def log_message(self, format, *args): pass
    def _is_loopback(self) -> bool: return self.client_address[0] in ("127.0.0.1", "::1")
    def _security_headers(self, allow_file_cors: bool = False):
        origin, host = self.headers.get("Origin") or "", self.headers.get("Host") or ""
        if origin and (origin == f"http://{host}" or origin == f"https://{host}"): self.send_header("Access-Control-Allow-Origin", origin)
        elif allow_file_cors and origin == "null": self.send_header("Access-Control-Allow-Origin", "null"); self.send_header("Access-Control-Allow-Private-Network", "true")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Vault-Key, X-Bridge-Token, X-Migrate-Key, X-Client-Id, X-Client-Label, X-Peer-Token")
        self.send_header("X-Content-Type-Options", "nosniff"); self.send_header("Referrer-Policy", "no-referrer"); self.send_header("X-Frame-Options", "DENY")
    def _is_authorized(self, qs=None) -> bool:
        tok = self.headers.get("X-Bridge-Token") or (qs.get("token", [""])[0] if qs else "")
        if tok and safe_eq(tok, AUTH_TOKEN): return True
        pt = self.headers.get("X-Peer-Token") or ""
        if not pt: return False
        with PEERS_LOCK: return any(safe_eq(pt, v) for v in PEER_TOKENS_ISSUED.values())
    def _send_json(self, code: int, obj: dict, allow_file_cors: bool = False, extra_headers=None, close_conn: bool = False):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        if close_conn: self.close_connection = True
        self.send_response(code); self._security_headers(allow_file_cors=allow_file_cors)
        self.send_header("Content-Type", "application/json; charset=utf-8"); self.send_header("Cache-Control", "no-store"); self.send_header("Content-Length", str(len(body)))
        if close_conn: self.send_header("Connection", "close")
        if extra_headers:
            for k, v in extra_headers: self.send_header(k, v)
        self.end_headers(); self.wfile.write(body)
    def _read_body(self, max_bytes: int) -> bytes:
        raw_len = self.headers.get("Content-Length")
        if raw_len is None: return b""
        try: n = int(raw_len)
        except ValueError: raise ValueError("Invalid Content-Length")
        if n < 0 or n > max_bytes: raise ValueError("Payload exceeds limit")
        return self.rfile.read(n) if n > 0 else b""
    def _handle_peer_proxy(self, method: str, target_node: str, sub_path: str, qs_raw: str):
        with PEERS_LOCK: peer = dict(PAIRED_PEERS[target_node]) if target_node in PAIRED_PEERS else None
        if not peer: return self._send_json(404, {"ok": False, "error": "Unknown peer"})
        url = peer["baseUrl"].rstrip("/") + sub_path + (("?" + qs_raw) if qs_raw else "")
        headers = {"X-Peer-Token": peer["peerToken"], "X-Client-Id": self.headers.get("X-Client-Id") or "", "X-Client-Label": self.headers.get("X-Client-Label") or ""}
        for hk in ("Content-Type", "X-Vault-Key"):
            if hk in self.headers: headers[hk] = self.headers[hk]
        try: body_data = self._read_body(64*1024*1024) if method == "POST" else None
        except ValueError as ve: return self._send_json(400, {"ok": False, "error": str(ve)})
        req = urllib.request.Request(url, data=body_data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=8) as resp:
                rb = resp.read(); self.send_response(resp.status); self._security_headers()
                self.send_header("Content-Type", resp.headers.get("Content-Type", "application/json")); self.send_header("Content-Length", str(len(rb))); self.end_headers(); self.wfile.write(rb)
        except urllib.error.HTTPError as he:
            eb = he.read(); self.send_response(he.code); self._security_headers(); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(eb))); self.end_headers(); self.wfile.write(eb)
        except Exception as e: self._send_json(503, {"ok": False, "hostOffline": True, "error": f"First proxy offline: {e}"})

    def do_OPTIONS(self):
        p = urllib.parse.urlparse(self.path).path
        self.send_response(204); self._security_headers(allow_file_cors=p in ("/api/ping","/api/migrate_from_file","/api/migrate_frame","/api/finish_migration"))
        self.send_header("Content-Length", "0"); self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path); path, qs = parsed.path, urllib.parse.parse_qs(parsed.query)
        if path in ("/", "/index.html"):
            txt = INDEX_HTML_PATH.read_text(encoding="utf-8", errors="replace")
            meta = f'<meta name="chronoface-bridge-token" content="{AUTH_TOKEN}">\n</head>' if (self._is_loopback() or verify_lan_cookie(self.headers.get("Cookie", ""))) else '<meta name="chronoface-lan-pair-required" content="1">\n</head>'
            data = txt.replace("</head>", meta, 1).encode("utf-8")
            self.send_response(200); self._security_headers()
            self.send_header("Content-Security-Policy", "default-src 'self' 'unsafe-inline' blob: data:; script-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net https://unpkg.com blob:; worker-src 'self' blob:; connect-src 'self' https://cdn.jsdelivr.net https://unpkg.com blob: data:; img-src 'self' blob: data:; media-src 'self' blob: data:; frame-ancestors 'none'; object-src 'none'; base-uri 'self'")
            self.send_header("Content-Type", "text/html; charset=utf-8"); self.send_header("Cache-Control", "no-store"); self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data); return

        if path == '/chronoface-swiss.css':
            cp = verify_child_path(BASE_DIR, BASE_DIR / 'chronoface-swiss.css')
            if not cp.is_file(): return self._send_json(404, {'ok': False})
            data = cp.read_bytes()
            self.send_response(200); self._security_headers()
            self.send_header('Content-Type', 'text/css; charset=utf-8'); self.send_header('Cache-Control', 'no-store'); self.send_header('Content-Length', str(len(data))); self.end_headers(); self.wfile.write(data); return

        if path == '/api/ping':
            return self._send_json(200, {'ok': True, 'app': 'chronoface_bridge', 'nodeId': NODE_ID, 'nodeName': NODE_NAME, 'vaultDir': str(VAULT_DIR), 'indexPath': str(INDEX_HTML_PATH), 'hasVaultData': HAS_VAULT_DATA, 'sqliteVersion': sqlite3.sqlite_version, 'lanUrls': [f'http://{ip}:{BOUND_PORT}/' for ip in get_lan_ips()], 'serverMs': int(time.time()*1000)}, allow_file_cors=True)

        if not self._is_authorized(qs): return self._send_json(403, {"ok": False, "error": "Forbidden"})
        if path.startswith("/api/proxy/"):
            parts = path[len("/api/proxy/"):].split("/", 1)
            if len(parts) == 2: return self._handle_peer_proxy("GET", parts[0], "/" + parts[1], parsed.query)

        if path == "/api/heartbeat_stream":
            self.request.settimeout(None); self.close_connection = True
            self.send_response(200); self._security_headers(); self.send_header("Content-Type", "text/event-stream"); self.send_header("Cache-Control", "no-cache"); self.send_header("Connection", "close"); self.end_headers()
            q = collections.deque(maxlen=200)
            with SSE_LOCK: SSE_SUBSCRIBERS.append(q)
            try:
                lp = 0.0
                while not SHUTDOWN_EVENT.is_set():
                    while True:
                        try: chunk = q.popleft()
                        except IndexError: break
                        self.wfile.write(chunk)
                    now = time.time()
                    if now - lp >= 1.5: self.wfile.write(b": ping\n\n"); lp = now
                    self.wfile.flush(); time.sleep(0.25)
            except Exception: pass
            finally:
                with SSE_LOCK:
                    try: SSE_SUBSCRIBERS.remove(q)
                    except ValueError: pass
            return

        if path == "/api/catalog":
            idx = db_read(build_portfolio_index); out = []
            for pr in idx["profiles"]:
                lk = prune_and_get_lock(pr["id"])
                pr["locked"] = lk is not None; pr["lockedBy"] = lk["client_label"] if lk else None; out.append(pr)
            return self._send_json(200, {"ok": True, "nodeId": NODE_ID, "nodeName": NODE_NAME, "profiles": out})

        if path == "/api/peers":
            rem = []
            with PEERS_LOCK: peers_copy = [(k, dict(v)) for k, v in PAIRED_PEERS.items()]
            for nid, peer in peers_copy:
                try:
                    req = urllib.request.Request(peer["baseUrl"].rstrip("/") + "/api/catalog", headers={"X-Peer-Token": peer["peerToken"]})
                    with urllib.request.urlopen(req, timeout=1.5) as resp:
                        for it in json.loads(resp.read().decode("utf-8")).get("profiles", []): it["remoteOnline"] = True; it["peerUrl"] = peer["baseUrl"]; rem.append(it)
                except Exception: rem.append({"id": "__offline__", "name": f"[{peer.get('nodeName', nid)} OFFLINE]", "ownerNodeId": nid, "ownerNodeName": peer.get("nodeName", nid), "remoteOnline": False})
            now_s = time.time()
            with PEERS_LOCK: disc = [dict(v) for v in DISCOVERED_PEERS.values() if now_s - v["lastSeen"] < 12 and v["nodeId"] not in PAIRED_PEERS and v["nodeId"] != NODE_ID]
            return self._send_json(200, {"ok": True, "nodeId": NODE_ID, "nodeName": NODE_NAME, "remoteProfiles": rem, "discovered": disc})

        if path == "/api/state":
            def _load(conn):
                idx = build_portfolio_index(conn)
                if not idx["profiles"]: return idx, None, None
                req_pid = qs.get("profileId", [None])[0]; pid = req_pid or idx["activeProfileId"]; prof = build_profile_dict(conn, pid)
                if prof is None and not req_pid and idx["profiles"]: pid = idx["profiles"][0]["id"]; prof = build_profile_dict(conn, pid)
                return idx, pid, prof
            idx, pid, prof = db_read(_load)
            if not idx["profiles"]: return self._send_json(200, {"ok": True, "empty": True, "nodeId": NODE_ID, "nodeName": NODE_NAME})
            lk = prune_and_get_lock(pid) if prof else None
            return self._send_json(200, {"ok": True, "empty": prof is None, "nodeId": NODE_ID, "nodeName": NODE_NAME, "portfolioIndex": idx, "profile": prof, "lock": lk})

        if path == "/api/audit_export":
            rows = db_read(lambda c: c.execute("SELECT ts_ms, profile_id, photo_id, client_label, action_type, payload_json FROM audit_log ORDER BY audit_id DESC LIMIT 5000").fetchall())
            buf = io.StringIO(); w = csv.writer(buf); w.writerow(["ts_ms", "profile_id", "photo_id", "clerk", "action_type", "payload_json"])
            for r in rows: w.writerow([r["ts_ms"], r["profile_id"], r["photo_id"] or "", r["client_label"] or "", r["action_type"], r["payload_json"]])
            raw = buf.getvalue().encode("utf-8")
            self.send_response(200); self._security_headers(); self.send_header("Content-Type", "text/csv; charset=utf-8"); self.send_header("Content-Disposition", "attachment; filename=chronoface_audit_log.csv"); self.send_header("Content-Length", str(len(raw))); self.end_headers(); self.wfile.write(raw); return

        if path == "/api/frame":
            vkey = qs.get("key", [""])[0]
            if not vkey: self.send_response(400); self._security_headers(); self.send_header("Content-Length", "0"); self.end_headers(); return
            try:
                fp = verify_child_path(FRAMES_DIR, FRAMES_DIR / f"{safe_name(vkey)}.jpg")
                if not fp.is_file() and "::" in vkey:
                    fp2 = verify_child_path(FRAMES_DIR, FRAMES_DIR / f"{safe_name(vkey.split('::')[-1])}.jpg")
                    if fp2.is_file(): fp = fp2
            except ValueError: self.send_response(400); self._security_headers(); self.send_header("Content-Length", "0"); self.end_headers(); return
            if not fp.is_file(): self.send_response(404); self._security_headers(); self.send_header("Content-Length", "0"); self.end_headers(); return
            raw = fp.read_bytes(); self.send_response(200); self._security_headers(); self.send_header("Content-Type", "image/jpeg"); self.send_header("Cache-Control", "private, max-age=86400"); self.send_header("Content-Length", str(len(raw))); self.end_headers(); self.wfile.write(raw); return

        self._send_json(404, {"ok": False})

    def do_POST(self):
        global HAS_VAULT_DATA
        parsed = urllib.parse.urlparse(self.path); path = parsed.path

        if path == "/api/lan_pair":
            try:
                code = (json.loads(self._read_body(4096).decode("utf-8")).get("code") or "").strip().upper()
                if not safe_eq(code, LAN_PAIR_CODE): return self._send_json(403, {"ok": False, "error": "Invalid code"})
                cv = sign_lan_cookie(secrets.token_hex(16))
                return self._send_json(200, {"ok": True, "token": AUTH_TOKEN}, extra_headers=[("Set-Cookie", f"cf_lan_auth={cv}; Path=/; HttpOnly; SameSite=Lax")])
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/peer/accept_pair":
            try:
                body = json.loads(self._read_body(4096).decode("utf-8"))
                if not safe_eq((body.get("code") or "").strip().upper(), LAN_PAIR_CODE): return self._send_json(403, {"ok": False})
                ptok = secrets.token_urlsafe(24)
                with PEERS_LOCK: PEER_TOKENS_ISSUED[safe_name(body.get("nodeId") or "")] = ptok; atomic_write_bytes_retry(PEER_TOKENS_FILE, json.dumps(PEER_TOKENS_ISSUED, indent=2).encode("utf-8"))
                return self._send_json(200, {"ok": True, "nodeId": NODE_ID, "nodeName": NODE_NAME, "peerToken": ptok})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/migrate_from_file":
            has_profs = HAS_VAULT_DATA
            if has_profs and not self._is_authorized(): return self._send_json(403, {"ok": False}, allow_file_cors=True)
            try:
                pl = json.loads(self._read_body(64 * 1024 * 1024).decode("utf-8")); idx_obj, profs = pl.get("portfolioIndex"), pl.get("profiles") or {}
                if not has_profs and idx_obj and profs:
                    ap = idx_obj.get("activeProfileId") or "default"
                    db_write(lambda c: [upsert_full_profile_tx(c, str(pid), ps, ap, "FileMigration", force_replace=False) for pid, ps in profs.items() if isinstance(ps, dict)])
                return self._send_json(200, {"ok": True, "migrateKey": ONE_TIME_MIGRATE_KEY}, allow_file_cors=True)
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)}, allow_file_cors=True)

        if path == "/api/migrate_frame":
            mk = self.headers.get("X-Migrate-Key") or ""
            if not (self._is_authorized() or (bool(mk) and safe_eq(mk, ONE_TIME_MIGRATE_KEY))): return self._send_json(403, {"ok": False}, allow_file_cors=True)
            vkey = self.headers.get("X-Vault-Key") or ""
            if not vkey: return self._send_json(400, {"ok": False, "error": "Missing vault key"}, allow_file_cors=True)
            try:
                raw = self._read_body(25 * 1024 * 1024)
                if not raw: return self._send_json(400, {"ok": False, "error": "Empty body"}, allow_file_cors=True)
                fp = verify_child_path(FRAMES_DIR, FRAMES_DIR / f"{safe_name(vkey)}.jpg")
                with FILE_LOCK:
                    if not fp.is_file(): atomic_write_bytes_retry(fp, raw)
                return self._send_json(200, {"ok": True}, allow_file_cors=True)
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)}, allow_file_cors=True)

        if path == "/api/finish_migration": return self._send_json(200, {"ok": True}, allow_file_cors=True)
        if not self._is_authorized(): return self._send_json(403, {"ok": False, "error": "Forbidden"})
        if path.startswith("/api/proxy/"):
            parts = path[len("/api/proxy/"):].split("/", 1)
            if len(parts) == 2: return self._handle_peer_proxy("POST", parts[0], "/" + parts[1], parsed.query)

        if path == "/api/peer/connect":
            try:
                body = json.loads(self._read_body(8192).decode("utf-8")); base_url = (body.get("baseUrl") or "").strip().rstrip("/")
                req = urllib.request.Request(base_url + "/api/peer/accept_pair", data=json.dumps({"nodeId": NODE_ID, "code": (body.get("code") or "").strip().upper()}).encode("utf-8"), headers={"Content-Type": "application/json"}, method="POST")
                with urllib.request.urlopen(req, timeout=4) as resp: res = json.loads(resp.read().decode("utf-8"))
                entry = {"nodeId": res["nodeId"], "nodeName": res["nodeName"], "baseUrl": base_url, "peerToken": res["peerToken"]}
                with PEERS_LOCK: PAIRED_PEERS[res["nodeId"]] = entry; atomic_write_bytes_retry(PEERS_FILE, json.dumps(PAIRED_PEERS, indent=2).encode("utf-8"))
                return self._send_json(200, {"ok": True, "peer": entry})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        cid = self.headers.get("X-Client-Id") or ""
        clab = urllib.parse.unquote(self.headers.get("X-Client-Label") or "").strip()[:80] or self.client_address[0]

        if path == "/api/lock/acquire":
            try:
                pid = str(json.loads(self._read_body(4096).decode("utf-8")).get("profileId") or "default")
                def _acq(conn):
                    now = int(time.time() * 1000); conn.execute("DELETE FROM profile_locks WHERE last_beat_ms < ?", (now - LOCK_TTL_MS,))
                    cur = conn.execute("SELECT * FROM profile_locks WHERE profile_id=?", (pid,)).fetchone()
                    if cur is None or safe_eq(cur["client_id"], cid):
                        newly, acq = (cur is None), (cur["acquired_ms"] if cur else now)
                        conn.execute("INSERT INTO profile_locks (profile_id, client_id, client_label, ip, acquired_ms, last_beat_ms) VALUES (?,?,?,?,?,?) ON CONFLICT(profile_id) DO UPDATE SET client_id=excluded.client_id, client_label=excluded.client_label, ip=excluded.ip, last_beat_ms=excluded.last_beat_ms", (pid, cid, clab, self.client_address[0], acq, now))
                        return True, newly, {"profileId": pid, "clientId": cid, "clientLabel": clab, "ip": self.client_address[0], "acquiredMs": acq, "lastBeatMs": now}
                    return False, False, {"profileId": pid, "clientId": cur["client_id"], "clientLabel": cur["client_label"], "ip": cur["ip"], "acquiredMs": cur["acquired_ms"], "lastBeatMs": cur["last_beat_ms"]}
                own, newly, lk = db_write(_acq)
                if own and newly: broadcast_sse("lock_changed", {"profileId": pid, "locked": True, "holder": clab})
                return self._send_json(200, {"ok": True, "owner": own, "lock": lk})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/lock/release":
            try:
                pid = json.loads(self._read_body(4096).decode("utf-8")).get("profileId")
                def _rel(conn):
                    cur = conn.execute("SELECT client_id FROM profile_locks WHERE profile_id=?", (pid,)).fetchone()
                    if cur and safe_eq(cur["client_id"], cid): conn.execute("DELETE FROM profile_locks WHERE profile_id=?", (pid,)); return True
                    return False
                if db_write(_rel): broadcast_sse("lock_changed", {"profileId": pid, "locked": False})
                return self._send_json(200, {"ok": True})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/journal":
            try:
                ev = json.loads(self._read_body(2 * 1024 * 1024).decode("utf-8")); pid = str(ev.get("profileId") or "default"); et = str(ev.get("type") or "event"); now_ms = safe_int(ev.get("tsMs"), int(time.time() * 1000))
                def _jrn(conn):
                    ok_lk, holder = check_lock_tx(conn, pid, cid)
                    if not ok_lk: return False, holder
                    if et == "batch_delta" and isinstance(ev.get("events"), list):
                        for sub in ev["events"]: apply_journal_event_tx(conn, sub, cid, clab)
                    else: apply_journal_event_tx(conn, ev, cid, clab)
                    return True, None
                ok_lk, holder = db_write(_jrn)
                if not ok_lk: return self._send_json(423, {"ok": False, "locked": True, "holder": holder})
                broadcast_sse("profile_updated", {"profileId": pid, "by": cid, "ts": now_ms})
                print(f"[{time.strftime('%H:%M:%S')}.{now_ms%1000:03d}] SQLITE-COMMIT [{clab}] [{pid}] {et} {ev.get('photoId') or ''}")
                return self._send_json(200, {"ok": True})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/snapshot":
            try:
                pl = json.loads(self._read_body(64 * 1024 * 1024).decode("utf-8")); prof, idx_obj = pl.get("profile"), pl.get("portfolioIndex")
                force_replace = bool(pl.get("forceReplace"))
                if not isinstance(prof, dict): raise ValueError("Missing profile")
                pid = str(prof.get("profileId") or "default"); ap = idx_obj.get("activeProfileId") if isinstance(idx_obj, dict) else None
                def _snap(conn):
                    ok_lk, holder = check_lock_tx(conn, pid, cid)
                    if not ok_lk: return False, holder
                    upsert_full_profile_tx(conn, pid, prof, ap, clab, force_replace=force_replace)
                    conn.execute("INSERT INTO audit_log (ts_ms, profile_id, photo_id, client_id, client_label, action_type, payload_json) VALUES (?,?,?,?,?,?,?)",
                                 (int(time.time()*1000), pid, None, cid, clab, "snapshot_commit", json.dumps({"count": len(prof.get("photos") or []), "force": force_replace})))
                    return True, None
                ok_lk, holder = db_write(_snap)
                if not ok_lk: return self._send_json(423, {"ok": False, "locked": True, "holder": holder})
                broadcast_sse("profile_updated", {"profileId": pid, "by": cid, "snapshot": True})
                return self._send_json(200, {"ok": True})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/frame":
            vkey = self.headers.get("X-Vault-Key") or urllib.parse.parse_qs(parsed.query).get("key", [""])[0]
            try:
                raw = self._read_body(25 * 1024 * 1024)
                if not vkey or not raw: return self._send_json(400, {"ok": False})
                fp = verify_child_path(FRAMES_DIR, FRAMES_DIR / f"{safe_name(vkey)}.jpg")
                with FILE_LOCK:
                    if not fp.is_file() or fp.stat().st_size < 100: atomic_write_bytes_retry(fp, raw)
                return self._send_json(200, {"ok": True, "file": fp.name}, close_conn=True)
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/delete_profile":
            try:
                pl = json.loads(self._read_body(1024 * 1024).decode("utf-8")); del_id = str(pl.get("profileId") or ""); ap = (pl.get("portfolioIndex") or {}).get("activeProfileId")
                if not del_id: return self._send_json(400, {"ok": False, "error": "Missing profileId"})
                def _del(conn):
                    ok_lk, holder = check_lock_tx(conn, del_id, cid)
                    if not ok_lk: return False, holder
                    conn.execute("DELETE FROM profiles WHERE profile_id=?", (del_id,))
                    conn.execute("DELETE FROM profile_locks WHERE profile_id=?", (del_id,))
                    if ap: conn.execute("INSERT INTO kv_meta (k, v) VALUES ('active_profile_id', ?) ON CONFLICT(k) DO UPDATE SET v=excluded.v", (str(ap),))
                    conn.execute("INSERT INTO audit_log (ts_ms, profile_id, photo_id, client_id, client_label, action_type, payload_json) VALUES (?,?,?,?,?,?,?)", (int(time.time()*1000), del_id, None, cid, clab, "profile_delete", "{}"))
                    return True, None
                ok_lk, holder = db_write(_del)
                if not ok_lk: return self._send_json(423, {"ok": False, "locked": True, "holder": holder})
                HAS_VAULT_DATA = db_read(lambda c: c.execute("SELECT COUNT(*) FROM profiles").fetchone()[0] > 0)
                broadcast_sse("lock_changed", {"profileId": del_id, "deleted": True})
                return self._send_json(200, {"ok": True})
            except Exception as e: return self._send_json(400, {"ok": False, "error": str(e)})

        if path == "/api/shutdown":
            self._send_json(200, {"ok": True}, close_conn=True)
            SHUTDOWN_EVENT.set()
            def _stop():
                time.sleep(0.25)
                if SERVER_REF is not None:
                    try: SERVER_REF.shutdown()
                    except Exception: os._exit(0)
                else: checkpoint_and_backup(truncate=True); close_db(); os._exit(0)
            threading.Thread(target=_stop, daemon=True).start(); return
        self._send_json(404, {"ok": False})

def background_backup_and_discovery():
    def _bak():
        checkpoint_and_backup(truncate=False)
        while not SHUTDOWN_EVENT.wait(45.0): checkpoint_and_backup(truncate=False)
    def _bc():
        try: sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        except Exception: return
        while not SHUTDOWN_EVENT.wait(2.5):
            try:
                ips = get_lan_ips()
                if ips: sock.sendto(json.dumps({"app": "chronoface_discovery", "nodeId": NODE_ID, "nodeName": NODE_NAME, "url": f"http://{ips[0]}:{BOUND_PORT}", "port": BOUND_PORT}).encode("utf-8"), ("255.255.255.255", UDP_DISCOVERY_PORT))
            except Exception: pass
    def _ls():
        try: sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); sock.settimeout(2.0); sock.bind(("", UDP_DISCOVERY_PORT))
        except Exception: return
        while not SHUTDOWN_EVENT.is_set():
            try:
                data, addr = sock.recvfrom(4096); msg = json.loads(data.decode("utf-8"))
                if msg.get("app") == "chronoface_discovery" and msg.get("nodeId") != NODE_ID:
                    with PEERS_LOCK: DISCOVERED_PEERS[msg["nodeId"]] = {"nodeId": msg["nodeId"], "nodeName": msg.get("nodeName", addr[0]), "url": f"http://{addr[0]}:{int(msg.get('port', PREFERRED_PORT))}", "lastSeen": time.time()}
            except Exception: pass
    for fn in (_bak, _bc, _ls): threading.Thread(target=fn, daemon=True).start()

def check_same_vault_running(port: int) -> bool:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/ping", timeout=0.6) as r:
            d = json.loads(r.read().decode("utf-8"))
            return d.get("app") == "chronoface_bridge" and os.path.normcase(os.path.normpath(d.get("vaultDir") or "")) == os.path.normcase(os.path.normpath(str(VAULT_DIR)))
    except Exception: return False

def check_windows_firewall():
    if os.name != "nt": return "N/A"
    try:
        r = subprocess.run(["netsh", "advfirewall", "firewall", "show", "rule", "name=ChronoFace_Lab_47291"], capture_output=True, text=True)
        return "OPEN (TCP 47291 / UDP 47292 allowed)" if r.returncode == 0 else "RESTRICTED (Re-run updated .bat as Admin or allow Python)"
    except Exception: return "Unknown"

def run_server():
    global BOUND_PORT, SERVER_REF
    if check_same_vault_running(PREFERRED_PORT):
        url = f"http://127.0.0.1:{PREFERRED_PORT}/"; print(f"Server active at {url}. Opening browser..."); webbrowser.open(url); return
    init_sqlite_schema(); migrate_legacy_json_to_sqlite()
    sv_tuple = tuple(int(x) for x in sqlite3.sqlite_version.split(".")[:3])
    wal_note = "OK (>=3.51.3 + single serialized conn)" if sv_tuple >= (3, 51, 3) else "PROTECTED (single serialized conn active; mitigates WAL-reset bug)"
    try: server = QuietThreadingHTTPServer(("0.0.0.0", PREFERRED_PORT), BridgeHandler)
    except OSError: server = QuietThreadingHTTPServer(("0.0.0.0", 0), BridgeHandler)
    SERVER_REF = server; BOUND_PORT = server.server_address[1]; lu = f"http://127.0.0.1:{BOUND_PORT}/"; lurls = [f"http://{ip}:{BOUND_PORT}/" for ip in get_lan_ips()]
    def _on_sig(signum, frame): SHUTDOWN_EVENT.set(); threading.Thread(target=lambda: server.shutdown(), daemon=True).start()
    for _sig in (getattr(signal, "SIGTERM", None), getattr(signal, "SIGBREAK", None)):
        if _sig is not None:
            try: signal.signal(_sig, _on_sig)
            except Exception: pass
    background_backup_and_discovery()
    print("=" * 72)
    print(f"  CHRONOFACE ACID SQLITE WAL SERVER v7 | Node: {NODE_NAME} ({NODE_ID})")
    print(f"  SQLite Engine  : {sqlite3.sqlite_version} | {wal_note}")
    print(f"  HTML Source    : {INDEX_HTML_PATH}")
    print(f"  SQLite Vault   : {DB_PATH}")
    print(f"  Native Mirrors : {BACKUPS_DIR} (3 hot DB + JSON mirror)")
    print(f"  Local URL      : {lu}")
    print(f"  Primary Wi-Fi  : {lurls[0] if lurls else '(none)'}")
    if len(lurls) > 1: print(f"  Other IPs      : {', '.join(lurls[1:])}")
    print(f"  LAN PAIR CODE  : {LAN_PAIR_CODE}")
    print(f"  Firewall Check : {check_windows_firewall()}")
    print("  KEEP WINDOW OPEN WHILE WORKING. Tabs stay safe locally if closed.")
    print("=" * 72)
    threading.Timer(0.35, lambda: webbrowser.open(lu)).start()
    try: server.serve_forever()
    except KeyboardInterrupt: SHUTDOWN_EVENT.set()
    finally:
        SHUTDOWN_EVENT.set()
        print("\n[SHUTDOWN] Checkpointing SQLite WAL, saving hot backups & JSON mirror...")
        checkpoint_and_backup(truncate=True)
        close_db()
        try: server.server_close()
        except Exception: pass

if __name__ == "__main__":
    run_server()
