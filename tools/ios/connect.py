"""Read-only App Store Connect queries for the existing PUNCH FACTORY app."""
import base64
import json
import re
import time
import datetime as dt
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, HTTPRedirectHandler, build_opener

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None

# The Authorization header must never follow a redirect.
urlopen = build_opener(NoRedirect()).open

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, utils

API = "https://api.appstoreconnect.apple.com/v1/"
PREVIOUS = 6
TARGET = 7  # Only this release pair may pass the delivery gates.


def base64url(raw):
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def encode(obj):
    return base64url(json.dumps(obj, separators=(",", ":")).encode())


def next_number(used):
    # Retroactively include uploads that failed processing and dotted predecessor versions.
    values = [str(v) for v in used]
    if any(not re.fullmatch(r"\d+(?:\.\d+){0,2}", v) for v in values):
        raise ValueError("Unrecognized App Store Connect build number")
    return max([0] + [int(v.split(".")[0]) for v in values]) + 1


class Connect:
    def __init__(self, config, key_id, issuer, private_key):
        self.config = config
        self.app = "apps/" + config["app_id"]
        self.key_id = key_id
        self.issuer = issuer
        self.signer = serialization.load_pem_private_key(private_key, password=None)
        if not isinstance(self.signer.curve, ec.SECP256R1):
            raise ValueError("Expected App Store Connect P-256 key")

    def token(self):
        now = int(time.time())
        header = encode(dict(alg="ES256", kid=self.key_id, typ="JWT"))
        claims = encode(dict(iss=self.issuer, iat=now-5, exp=now+600, aud="appstoreconnect-v1"))
        body = header + "." + claims
        signature = self.signer.sign(body.encode(), ec.ECDSA(hashes.SHA256()))
        r, s = utils.decode_dss_signature(signature)
        return body + "." + base64url(r.to_bytes(32,"big") + s.to_bytes(32,"big"))

    def get(self, url):
        if not url.startswith(API):
            raise ValueError("Unexpected pagination origin")
        request = Request(url, headers={"Authorization":"Bearer " + self.token()})
        for attempt in range(4):
            try:
                with urlopen(request, timeout=35) as response:
                    return json.load(response)
            except HTTPError as exc:
                if exc.code not in (429,500,502,503,504) or attempt == 3:
                    raise RuntimeError(f"App Store Connect returned HTTP {exc.code}") from None
                time.sleep(5 * (attempt + 1))

    def list(self, route, params):
        url = API + route + "?" + urlencode({"limit": 200, **params})
        seen = set()
        while url:
            if url in seen or url.partition('?')[0] != API + route:
                raise ValueError('Invalid or repeated inventory page')
            seen.add(url)
            page = self.get(url)
            if not isinstance(page['data'], list):
                raise ValueError('Invalid Apple collection')
            yield from page["data"]
            url = page.get("links", {}).get("next")

    def verify_existing(self):
        result = self.get(API + self.app)["data"]
        attrs = result["attributes"]
        if (result["id"], attrs["bundleId"], attrs["sku"]) != (
            self.config["app_id"], self.config["bundle_id"], self.config["sku"]
        ):
            raise ValueError("This App Store Connect record does not match PUNCH FACTORY")
        if attrs["name"].strip().casefold() != "punch factory":
            raise ValueError("Unexpected Apple app name")
        if attrs["primaryLocale"].split("-")[0] != self.config["primary_language"]:
            raise ValueError("Unexpected primary store language")

    def release(self, number):
        self.verify_existing()
        rows = list(self.list("builds", {"filter[app]":self.config["app_id"], "filter[version]":str(number),
            "filter[preReleaseVersion.version]":self.config["version"], "filter[preReleaseVersion.platform]":"IOS"}))
        if len(rows) != 1:
            raise RuntimeError(f"Expected exactly one Apple build {number}")
        attrs = rows[0]["attributes"]
        if (attrs["version"] != str(number) or attrs["processingState"] != "VALID"
                or attrs.get("expired") is not False):
            raise RuntimeError(f"Existing active VALID build {number} was not confirmed")
        if attrs.get("expirationDate"):
            expiry = dt.datetime.fromisoformat(attrs["expirationDate"].replace("Z","+00:00"))
            if expiry <= dt.datetime.now(dt.timezone.utc):
                raise RuntimeError("Prior build expired")
        return rows[0]["id"]

    def prior_release(self):
        return self.release(PREVIOUS)

    def inventory(self):
        self.verify_existing()
        builds = list(self.list("builds", {"filter[app]":self.config["app_id"],
            "filter[preReleaseVersion.platform]":"IOS"}))
        uploads = list(self.list(self.app + "/buildUploads", {"filter[platform]":"IOS"}))
        return builds, uploads

    def store_version(self):
        versions = list(self.list(self.app + '/appStoreVersions',
                        {'filter[versionString]': self.config['version'], 'filter[platform]':'IOS'}))
        if len(versions) != 1:
            raise RuntimeError('Expected a single existing iOS version')
        row = versions[0]['attributes']
        if (row.get('platform'), row.get('versionString')) != ('IOS', self.config['version']):
            raise RuntimeError('Unrelated store version')
        return row['appStoreState']

    @staticmethod
    def candidate(builds, uploads):
        return next_number([row["attributes"]["version"] for row in builds] +
                           [row["attributes"]["cfBundleVersion"] for row in uploads])

    def first_unused(self):
        return self.candidate(*self.inventory())

    def inspect_target(self, save):
        # Only safe status fields leave this process, never Apple response bodies.
        builds, uploads = self.inventory()
        versions = [row["attributes"]["version"] for row in builds]
        numbers = [row["attributes"]["cfBundleVersion"] for row in uploads]
        candidate = self.candidate(builds, uploads)
        def upload_status(row):
            value = row["attributes"].get("state")
            return value.get("state") if isinstance(value, dict) else value
        # Unknown or still pending transfers cannot authorize a new delivery.
        pending = sum(upload_status(r) not in ("COMPLETE", "FAILED", "INVALID", "CANCELED")
                      or (upload_status(r) == "COMPLETE" and r["attributes"]["cfBundleVersion"] not in versions)
                      for r in uploads)
        pending += sum(r["attributes"].get("processingState") not in ("VALID","FAILED","INVALID")
                       for r in builds)
        self.pending_transfers = pending
        save(pending_transfers=pending)
        target = getattr(self, "target", TARGET)
        current = [r for r in builds if r["attributes"]["version"] == str(target)]
        hits = [r for r in uploads if r["attributes"]["cfBundleVersion"] == str(target)]
        states = [upload_status(row) for row in hits]
        save(builds_checked=len(builds), uploads_checked=len(uploads), next_build=candidate,
             target_builds=len(current), target_uploads=len(hits), target_upload_states=states,
             target_processing=[r["attributes"]["processingState"] for r in current])
        for row in current:
            detail = self.get(API+"builds/"+row["id"]+"/buildBetaDetail")["data"]["attributes"]
            save(target_internal=detail["internalBuildState"])
        if str(PREVIOUS) not in versions:
            raise RuntimeError("Previous build missing from the iOS build inventory")
        return candidate

    def check_processing(self, number, save, timeout=1500):
        deadline = time.monotonic() + timeout
        version = self.config["version"]
        query = {"filter[app]":self.config["app_id"], "filter[version]":str(number),
                 "filter[preReleaseVersion.version]":version, "filter[preReleaseVersion.platform]":"IOS"}
        while time.monotonic() < deadline:
            builds = list(self.list("builds", query))
            if builds:
                if len(builds) != 1 or builds[0]["attributes"]["version"] != str(number):
                    raise RuntimeError("Unexpected build response")
                build = builds[0]
                state = build["attributes"]["processingState"]
                save(processing=state, build_resource=build["id"])
                if state in ("INVALID", "FAILED"):
                    raise RuntimeError("Apple rejected the uploaded build")
                if state == "VALID":
                    if build["attributes"].get("expired") is not False:
                        raise RuntimeError("Expired or unknown uploaded build")
                    beta = self.get(API + "builds/" + build["id"] + "/buildBetaDetail")["data"]["attributes"]
                    save(processing=state, internal=beta["internalBuildState"], external=beta["externalBuildState"])
                    return build["id"]
            else:
                uploads = self.list(self.app+"/buildUploads", {"filter[platform]":"IOS",
                    "filter[cfBundleShortVersionString]":version, "filter[cfBundleVersion]":str(number)})
                for row in uploads:
                    upload_state = row["attributes"]["state"]
                    if isinstance(upload_state, dict):
                        upload_state = upload_state.get("state")
                    save(upload_state=upload_state)
                    if upload_state in ("FAILED", "INVALID"):
                        raise RuntimeError("Apple reports a failed upload")
            time.sleep(30)
        raise TimeoutError("Upload accepted locally but Apple processing has not been confirmed")
