PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS realm (name TEXT PRIMARY KEY CHECK(name IN ('Sandbox','Production')));
CREATE UNIQUE INDEX IF NOT EXISTS one_realm ON realm((1));
-- No provider credentials, codes, wallet data or raw receipt. Once complete,
-- only an unlinkable status lookup survives for the 24-hour retry window.
CREATE TABLE IF NOT EXISTS deletion_jobs(
  receipt TEXT PRIMARY KEY, owner TEXT UNIQUE, started INTEGER NOT NULL,
  phase TEXT NOT NULL CHECK(phase IN ('revoking','erasing','confirmed','done','purged'))
);
CREATE TABLE IF NOT EXISTS players(
  owner TEXT PRIMARY KEY, handle TEXT UNIQUE NOT NULL, deleting INTEGER NOT NULL DEFAULT 0,
  revision INTEGER NOT NULL DEFAULT 0, progress TEXT, previous TEXT, cooldown INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL
);
-- A recreated account must reject sessions from its predecessor even after
-- the short-lived deletion fence expires. Cascades with this account.
CREATE TABLE IF NOT EXISTS session_epochs(
  owner TEXT PRIMARY KEY REFERENCES players(owner) ON DELETE CASCADE, since INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS entitlements(
  reference TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES players(owner) ON DELETE CASCADE,
  product TEXT NOT NULL, revoked INTEGER NOT NULL CHECK(revoked IN (0,1)), checked INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS access_overrides(
  owner TEXT PRIMARY KEY REFERENCES players(owner) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS ledger(
  reference TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES players(owner) ON DELETE CASCADE,
  currency TEXT NOT NULL CHECK(currency IN ('coins','diamonds','hint','undo')),
  delta INTEGER NOT NULL CHECK(delta<>0), kind TEXT NOT NULL, subject TEXT NOT NULL, created INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS balances ON ledger(owner,currency,delta);
CREATE UNIQUE INDEX IF NOT EXISTS unique_upgrade ON ledger(owner,subject) WHERE kind='city';
-- A server contribution can cover only part of a step after local earnings.
-- One debit per step, even when a pre-upgrade client retries the full price.
CREATE UNIQUE INDEX IF NOT EXISTS one_city_payment ON ledger(owner,subject) WHERE kind IN ('city','city_part');
CREATE INDEX IF NOT EXISTS by_kind ON ledger(owner,kind);
CREATE TABLE IF NOT EXISTS fences(reference TEXT PRIMARY KEY, expires INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS expiry ON fences(expires);
CREATE TRIGGER IF NOT EXISTS new_epoch AFTER INSERT ON players BEGIN
  INSERT INTO session_epochs(owner,since) VALUES(NEW.owner, max(NEW.created-300,coalesce(
    (SELECT expires-86400+1 FROM fences WHERE reference='uid:'||NEW.owner),0)));
END;
CREATE TABLE IF NOT EXISTS tickets(
  ticket TEXT PRIMARY KEY, owner TEXT NOT NULL REFERENCES players(owner) ON DELETE CASCADE,
  slot TEXT NOT NULL, platform TEXT NOT NULL, bucket INTEGER NOT NULL, created INTEGER NOT NULL,
  series TEXT, event TEXT UNIQUE, UNIQUE(owner,series)
);
CREATE INDEX IF NOT EXISTS ticket_day ON tickets(owner,bucket,slot);
CREATE INDEX IF NOT EXISTS ticket_expiry ON tickets(created);
CREATE TABLE IF NOT EXISTS daily(
  owner TEXT NOT NULL REFERENCES players(owner) ON DELETE CASCADE, day TEXT NOT NULL, PRIMARY KEY(owner,day)
);
CREATE TRIGGER IF NOT EXISTS safe_entry BEFORE INSERT ON ledger BEGIN
  SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM players WHERE owner=NEW.owner AND deleting=0)
     OR EXISTS(SELECT 1 FROM fences WHERE reference=NEW.reference)
     OR EXISTS(SELECT 1 FROM ledger WHERE reference=NEW.reference AND
       (owner<>NEW.owner OR currency<>NEW.currency OR subject<>NEW.subject OR kind<>NEW.kind OR delta<>NEW.delta))
    THEN RAISE(ABORT,'conflict') END;
  SELECT CASE WHEN NEW.delta<0 AND NEW.kind<>'refund'
     AND NOT EXISTS(SELECT 1 FROM ledger WHERE reference=NEW.reference)
     AND COALESCE((SELECT SUM(delta) FROM ledger WHERE owner=NEW.owner AND currency=NEW.currency),0)+NEW.delta<0
    THEN RAISE(ABORT,'funds') END;
  SELECT CASE WHEN NEW.kind='city' AND NOT EXISTS(SELECT 1 FROM ledger WHERE reference=NEW.reference)
    AND NEW.subject<>('city:'||(SELECT COUNT(*) FROM ledger WHERE owner=NEW.owner AND kind='city'))
    THEN RAISE(ABORT,'step') END;
END;
CREATE TRIGGER IF NOT EXISTS reserve_limit BEFORE INSERT ON tickets BEGIN
  SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM players WHERE owner=NEW.owner AND deleting=0 AND cooldown<=NEW.created)
     OR (SELECT COUNT(*) FROM tickets WHERE owner=NEW.owner AND bucket=NEW.bucket)>=6
     OR (SELECT COUNT(*) FROM tickets WHERE owner=NEW.owner AND bucket=NEW.bucket AND slot=NEW.slot)
         >=CASE WHEN NEW.slot='undo' THEN 2 ELSE 1 END
     OR (NEW.slot='daily_bonus' AND NOT EXISTS(SELECT 1 FROM daily WHERE owner=NEW.owner AND day=NEW.series))
    THEN RAISE(ABORT,'quota') END;
END;
CREATE TRIGGER IF NOT EXISTS reserve_wait AFTER INSERT ON tickets BEGIN
  UPDATE players SET cooldown=NEW.created+120 WHERE owner=NEW.owner;
END;
CREATE TRIGGER IF NOT EXISTS prevent_ticket_reuse BEFORE UPDATE OF event ON tickets
WHEN OLD.event IS NOT NULL AND NEW.event IS NOT OLD.event BEGIN
  SELECT RAISE(ABORT,'used');
END;
