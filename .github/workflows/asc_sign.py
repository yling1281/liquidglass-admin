"""Create an Apple Distribution cert + App Store provisioning profile via ASC API.

Requires: PyJWT, cryptography (pip install pyjwt cryptography)
Secrets come from GitHub Actions; no credentials are stored in code.
"""
import argparse
import base64
import json
import plistlib
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com/v1"
CSR_CN = "galc CI Distribution"
PROFILE_NAME = "galc App Store CI"
P12_PASS = "galcsign"


def call(method, path, token, body=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Authorization": "Bearer " + token, "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(API + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=45) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise RuntimeError("ASC %s %s -> %s: %s" % (method, path, e.code, e.read().decode("utf-8", "ignore")[:800]))


def wait_download(obj, token, kind):
    for _ in range(25):
        url = (obj.get("attributes") or {}).get("downloadUrl")
        if url:
            return url
        time.sleep(2)
        obj = call("GET", "/%s/%s" % (kind, obj["id"]), token)["data"]
    raise RuntimeError("No downloadUrl for %s %s" % (kind, obj["id"]))


def download(url, path):
    req = urllib.request.Request(url, headers={"User-Agent": "galc-ci"})
    with urllib.request.urlopen(req, timeout=60) as r:
        with open(path, "wb") as f:
            f.write(r.read())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--issuer", required=True)
    ap.add_argument("--key-id", required=True)
    ap.add_argument("--private-key", required=True)
    ap.add_argument("--bundle-id", default="com.galc.galc")
    ap.add_argument("--key-path", required=True)
    ap.add_argument("--csr-path", required=True)
    ap.add_argument("--out-dir", required=True)
    args = ap.parse_args()

    now = int(time.time())
    token = jwt.encode(
        {"iss": args.issuer, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        args.private_key,
        algorithm="ES256",
        headers={"kid": args.key_id},
    )
    if isinstance(token, bytes):
        token = token.decode("utf-8")

    teams = call("GET", "/teams", token).get("data", [])
    if not teams:
        raise RuntimeError("No teams visible to this API key")
    team_id = teams[0]["id"]
    print("team:", team_id, "bundle:", args.bundle_id, flush=True)

    # 1. Register Bundle ID if missing (409 = already exists, then re-query)
    bid_filter = urllib.parse.quote(args.bundle_id)
    bids = call("GET", "/bundleIds?filter[identifier]=" + bid_filter, token).get("data", [])
    if bids:
        bid_id = bids[0]["id"]
    else:
        try:
            r = call("POST", "/bundleIds", token, {
                "data": {"type": "bundleIds", "attributes": {
                    "identifier": args.bundle_id, "name": "galc", "platform": "IOS"}}
            })
            bid_id = r["data"]["id"]
        except RuntimeError as e:
            if "409" not in str(e):
                raise
            bids = call("GET", "/bundleIds?filter[identifier]=" + bid_filter, token).get("data", [])
            if not bids:
                raise
            bid_id = bids[0]["id"]
    print("bundleId resource:", bid_id, flush=True)

    # 2. Remove only certificates created by this workflow (avoid Apple's active cert limit)
    certs = call("GET", "/certificates?filter[certificateType]=IOS_DISTRIBUTION", token).get("data", [])
    for c in certs:
        name = (c.get("attributes") or {}).get("name") or ""
        if CSR_CN in name:
            print("delete old cert:", c["id"], flush=True)
            call("DELETE", "/certificates/" + c["id"], token)

    csr_b64 = base64.b64encode(open(args.csr_path, "rb").read()).decode("ascii")
    cert = call("POST", "/certificates", token, {
        "data": {"type": "certificates", "attributes": {
            "certificateType": "IOS_DISTRIBUTION", "csrContent": csr_b64}}
    })["data"]
    cer_path = args.out_dir + "/galc_dist.cer"
    pem_path = args.out_dir + "/galc_dist.pem"
    p12_path = args.out_dir + "/galc_dist.p12"
    download(wait_download(cert, token, "certificates"), cer_path)
    subprocess.check_call(["openssl", "x509", "-inform", "DER", "-in", cer_path, "-out", pem_path])
    subprocess.check_call(["openssl", "pkcs12", "-export", "-out", p12_path,
                           "-inkey", args.key_path, "-in", pem_path,
                           "-passout", "pass:" + P12_PASS])
    print("certificate:", cert["id"], flush=True)

    # 3. Remove only profiles created by this workflow, then create App Store profile
    profs = call("GET", "/profiles?filter[profileType]=APP_STORE", token).get("data", [])
    for p in profs:
        name = (p.get("attributes") or {}).get("name") or ""
        if name.startswith(PROFILE_NAME):
            print("delete old profile:", p["id"], flush=True)
            call("DELETE", "/profiles/" + p["id"], token)

    prof = call("POST", "/profiles", token, {
        "data": {
            "type": "profiles",
            "attributes": {"name": PROFILE_NAME, "profileType": "APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bid_id}},
                "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]},
            },
        }
    })["data"]
    prov_path = args.out_dir + "/galc_AppStore.mobileprovision"
    prov_plist = args.out_dir + "/galc_AppStore.plist"
    download(wait_download(prof, token, "profiles"), prov_path)
    subprocess.check_call(["security", "cms", "-D", "-i", prov_path, "-o", prov_plist])
    with open(prov_plist, "rb") as f:
        pl = plistlib.load(f)
    profile_uuid = pl["UUID"]
    team_in_profile = pl.get("TeamIdentifier", [team_id])[0]
    print("profile:", prof["id"], "uuid:", profile_uuid, flush=True)

    print("ASC_RESULT=" + json.dumps({
        "teamId": team_in_profile,
        "bundleId": args.bundle_id,
        "certificateId": cert["id"],
        "profileId": prof["id"],
        "profileUuid": profile_uuid,
        "p12": p12_path,
        "p12Password": P12_PASS,
        "mobileprovision": prov_path,
    }), flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        print("ASC_ERROR: %s" % e, file=sys.stderr, flush=True)
        sys.exit(1)
