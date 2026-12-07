# The site's TLS certificate

**Audience:** whoever gets the certificate from your certificate authority
(CA), and the engineer installing the site. Start a week ahead: issuance is
the longest lead time in the install (Part 0 of [install-aws.md](install-aws.md),
row 0.7). One evening of the GovCloud install went to a certificate that was
accepted with a warning and then failed in five places.

## The rule, in one table

The platform serves **one certificate for two host names** and trusts it
from the inside through **its own trust bundle**. Two files carry that:

| File | Holds | Goes to |
|---|---|---|
| `tls.crt` | The **leaf** (the server certificate) first, then **every intermediate**, in one PEM file | The secret the gateway serves (`<prefix>-platform/ctera-gateway-tls-crt` in your secret manager) |
| `ca-bundle.pem` | The **self-signed root** that anchors the chain, and only that | `sso.caBundle` in `customer-config.yaml` |
| `tls.key` | The leaf's private key, unencrypted PEM | The secret `<prefix>-platform/ctera-gateway-tls-key`, never a file you keep on disk |

**Why the root goes in the bundle even for a public CA.** The platform's own
components (sign-on, Dashboards, the workflows server, the gateway's own
gate) trust the platform's bundle plus `sso.caBundle`. They never read the
operating system's trust store. A public CA's root is in your browser; it
is not in the platform unless you put it in the bundle. Without it, the
sign-on address cannot be trusted and Dashboards, the workflows server and
the `gateway-routes-gate` hook fail right after the platform starts.

**Why the intermediates go in `tls.crt`.** The gateway serves exactly that
file. A client builds the chain from what it is sent: with the leaf alone it
cannot, and reports `UNABLE_TO_VERIFY_LEAF_SIGNATURE`. Putting the
intermediates in `ca-bundle.pem` instead does not help the clients that
connect to the gateway.

## What the certificate must be

- Valid for **both** host names, as subject alternative names: one
  certificate that lists both, or a **wildcard** for their parent domain
  (the platform accepts either). Two separate certificates are not
  supported: there is one gateway secret.
- At least **30 days** of validity left at handover (a warning under 60).
- Unencrypted PEM key matching the leaf.
- The user host's certificate must also be one **your CTERA Portal's Java
  runtime** trusts, by its default trust store: a public CA, or an internal
  CA already installed in the Portal's trust store. The Portal has no
  custom-CA setting. Check before the install; a failure shows up at the
  Portal's connection test ([portal-integration-aws.md](portal-integration-aws.md)).
- The names cannot be changed after the install, and the certificate is not
  imported into AWS Certificate Manager: the platform serves it itself.

## Prepare it: `cteraops cert prepare`

Give it whatever the CA sent: a zip, a folder, loose `.crt`, `.pem`, `.cer`
and `.key` files, or a `.pfx`.

```
cteraops cert prepare --from certs.zip
cteraops cert prepare --from ./from-the-ca/ --key key.pem
cteraops cert prepare --from site.pfx
```

It sorts the certificates, orders the chain (leaf, then intermediates),
finds the root, and writes two files in `./cert-prepared/`: `tls.crt` and
`ca-bundle.pem`. It checks what the install checks:

| Check | Fails when |
|---|---|
| The key matches the leaf | The key is for another certificate |
| The chain is complete | An intermediate is missing |
| A self-signed root anchors it | The root is missing (ask the CA for it; public roots are on the CA's website) |
| Both host names are covered | A name is not in the subject alternative names (a wildcard counts) |
| Dates | Under 30 days left (warning under 60) |

The key, name and expiry checks run when `cert prepare` has the key (pass
`--key`, or give a `.pfx`); without it the chain is still ordered and the
root found, and the output says the match was not checked. A private key is
not written to disk by `cert prepare`, except the one it extracts from a
`.pfx`, which it says so about (delete that file after the install). `up`
runs the same gate after
it has collected your answers and **before it downloads anything**: a FAIL
stops the run in the first minute.

Then:

- put `ca-bundle.pem` into `sso.caBundle` (`init` asks for the path);
- give `tls.crt` and the key to `up` when it asks, as paths.

## Check it by hand (what `cert prepare` does, in openssl)

```bash
openssl x509 -in tls.crt -noout -text | grep -A1 "Subject Alternative Name"
openssl x509 -in tls.crt -noout -enddate
# leaf, through the intermediates in the same file, to the root:
openssl verify -CAfile ca-bundle.pem -untrusted tls.crt tls.crt
# same hash = the key matches
openssl x509 -noout -modulus -in tls.crt | openssl md5
openssl rsa  -noout -modulus -in key.pem  | openssl md5
```

After the install, `cteraops diagnose` prints the chain the gateway serves
and the platform's trust bundle. A served chain of **one** certificate is
the leaf only.

## Change it later

| You want to | Do |
|---|---|
| Renew the certificate (the same CA), or replace a wrong one already on the site | `cteraops cert prepare`, then write it to the Secrets Manager with your own sign-in ([below](#replace-the-gateway-certificate)). The gateway picks it up within an hour; nothing restarts by hand. |
| Move to a CA with a different root, or from a temporary certificate to the real one | [install-aws.md Step 6.4](install-aws.md#step-64--move-to-the-real-certificate): trust both roots, serve the new certificate, then drop the old root |
| Fix a wrong certificate before the install is sealed | Fix the files and re-run `cteraops up`. When `up` says the certified release tag exists with different content, stop and call CTERA: release tags cannot be changed, and replacing one is a manual step CTERA performs on the site's Git service |

Components that read the trust only at start (Dashboards and others) are
restarted by the platform, one at a time, when the bundle changes.

### Replace the gateway certificate

Until a rotate command is available, this is done by hand:

1. Build the files:
   `cteraops cert prepare --from <the files the authority sent> --key <key file> --host <admin host> --host <user host>`
   writes `cert-prepared/tls.crt` (leaf, then every intermediate).
2. Write them to the site's Secrets Manager with **your own** AWS sign-in
   (a person's, or an automation identity of yours; not a platform tier
   role). That identity needs `secretsmanager:PutSecretValue` on
   `arn:<partition>:secretsmanager:<region>:<account>:secret:<prefix>-platform/ctera-gateway-tls-*`;
   without it the call is refused. The secret names carry the site's
   `<prefix>-platform/` prefix. The second line only when the key changed:
   ```
   aws secretsmanager put-secret-value --region <region> --secret-id <prefix>-platform/ctera-gateway-tls-crt --secret-string file://cert-prepared/tls.crt
   aws secretsmanager put-secret-value --region <region> --secret-id <prefix>-platform/ctera-gateway-tls-key --secret-string file://<your key file>
   ```
3. The gateway picks the new pair up at its next refresh, within an hour;
   a renewal with the same root needs no restart. Confirm with
   `cteraops verify-admin`.
4. The root (the one in `sso.caBundle`) must not change: a new root
   follows [install-aws.md Step 6.4](install-aws.md#step-64--move-to-the-real-certificate).
   A certificate that is not served after an hour, or anything else: stop
   and call CTERA.
