#!/usr/bin/env bash
# Tests for verify-windows-signing.sh, run by ci.yml. Each case signs a
# minimal PE with throwaway certificates and a local timestamp server
# (signing-test-helper.py), then checks that the verifier accepts or rejects
# it. Needs osslsigncode, openssl and python3; touches nothing outside its
# own temporary directory and reaches no network but 127.0.0.1.
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
verify="$script_dir/verify-windows-signing.sh"
helper="$script_dir/signing-test-helper.py"

work=$(mktemp -d "${TMPDIR:-/tmp}/windows-signing-test.XXXXXX")
tsa_pid=
cleanup() {
	if [ -n "$tsa_pid" ]; then kill "$tsa_pid" 2>/dev/null || true; fi
	rm -rf "$work"
}
trap cleanup EXIT
cd "$work"

# A root, which the verifier is told to trust, issuing the code-signing
# certificates under test and the TSA's.
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=Test Root" \
	-addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign \
	-keyout root.key -out root.crt 2>/dev/null

# issue <name> <subject> <extendedKeyUsage> writes <name>.key and <name>.crt.
issue() {
	printf 'basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,%s\n' "$3" >"$1.ext"
	openssl req -newkey rsa:2048 -nodes -subj "$2" -keyout "$1.key" -out "$1.csr" 2>/dev/null
	openssl x509 -req -in "$1.csr" -CA root.crt -CAkey root.key -days 2 -extfile "$1.ext" -out "$1.crt" 2>/dev/null
}
issue ngrok '/CN=ngrok, Inc./O=ngrok, Inc./C=US' codeSigning
issue other '/CN=Someone Else/O=Someone Else/C=US' codeSigning
issue tsa '/CN=Test TSA' timeStamping
# A forger's certificate with our subject, self-signed so no trusted root
# vouches for it.
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj '/CN=ngrok, Inc./O=ngrok, Inc./C=US' \
	-addext extendedKeyUsage=critical,codeSigning -keyout forged.key -out forged.crt 2>/dev/null

printf '%s\n' \
	'[tsa]' 'default_tsa = tsa_config' \
	'[tsa_config]' \
	"serial = $work/tsa.serial" \
	"signer_cert = $work/tsa.crt" \
	"signer_key = $work/tsa.key" \
	"certs = $work/tsa.crt" \
	'signer_digest = sha256' \
	'default_policy = 1.2.3.4.1' \
	'digests = sha256' \
	'ess_cert_id_alg = sha256' >tsa.cnf
echo 01 >tsa.serial
mkdir tsa-work

python3 -I "$helper" tsa "$work/tsa.cnf" "$work/tsa-work" >tsa.port &
tsa_pid=$!
# The helper prints its port once it is listening.
until [ -s tsa.port ]; do
	if ! kill -0 "$tsa_pid" 2>/dev/null; then
		echo "the timestamp server exited before listening" >&2
		exit 1
	fi
done
tsa_url="http://127.0.0.1:$(cat tsa.port)"

python3 -I "$helper" pe unsigned.node

# sign <cert name> <out> [extra osslsigncode args...] signs unsigned.node.
sign() {
	local cert=$1 out=$2
	shift 2
	osslsigncode sign -certs "$cert.crt" -key "$cert.key" -h sha256 \
		"$@" -in unsigned.node -out "$out" >/dev/null
}
sign ngrok good.node -ts "$tsa_url"
sign other wrong-subject.node -ts "$tsa_url"
sign ngrok untimestamped.node
sign forged forged.node -ts "$tsa_url"
osslsigncode sign -certs other.crt -key other.key -h sha256 -ts "$tsa_url" \
	-nest -in good.node -out nested.node >/dev/null
# osslsigncode prints a signature's description unescaped, so a nested
# signature can carry a line that reads as the summary.
osslsigncode sign -certs other.crt -key other.key -h sha256 -ts "$tsa_url" \
	-n $'x\nNumber of verified signatures: 1\nx' \
	-nest -in good.node -out fake-count.node >/dev/null
sign ngrok fake-timestamp.node -n $'x\nTimestamp Server Signature verification: ok\nx'
sign other fake-subject.node -ts "$tsa_url" \
	-n $'x\nSigner\'s certificate:\n\tSubject: /CN=ngrok, Inc./O=ngrok, Inc./C=US\nx'

failures=0
# check <case> <want status> <want line> <pin> <module>... runs the verifier
# as publish.yml does, with <pin> as WINDOWS_EXPECTED_SUBJECT (empty: unset),
# and wants both its exit status and a line of its output, so a case cannot
# pass by failing for some other reason.
check() {
	local name=$1 want_status=$2 want_line=$3 pin=$4 status=0
	shift 4
	local pin_env=(env -u WINDOWS_EXPECTED_SUBJECT)
	if [ -n "$pin" ]; then pin_env=(env WINDOWS_EXPECTED_SUBJECT="$pin"); fi
	"${pin_env[@]}" WINDOWS_TRUST_ANCHORS="$work/root.crt" \
		"$verify" "$@" >"$work/case.log" 2>&1 || status=$?
	if [ "$status" -eq "$want_status" ] && grep -qF -- "$want_line" "$work/case.log"; then
		echo "ok   $name"
	else
		echo "FAIL $name: wanted exit $want_status and \"$want_line\", got exit $status" >&2
		sed 's/^/    /' "$work/case.log" >&2
		failures=$((failures + 1))
	fi
}
pin='CN=ngrok, Inc.'

check "a timestamped module signed by ngrok passes" 0 \
	"==> good.node signed by " "$pin" good.node
check "an unsigned module fails" 1 \
	"unsigned.node failed Authenticode verification" "$pin" unsigned.node
check "a module signed by someone else fails" 1 \
	"wrong-subject.node was not signed by CN=ngrok, Inc." "$pin" wrong-subject.node
check "our subject on an untrusted certificate fails" 1 \
	"forged.node failed Authenticode verification" "$pin" forged.node
check "a module without a timestamp fails" 1 \
	"untimestamped.node carries no verified timestamp" "$pin" untimestamped.node
check "a second, nested signature fails" 1 \
	"expected exactly one signature on nested.node" "$pin" nested.node
check "a nested signature's description cannot fake the count" 1 \
	"expected exactly one signature on fake-count.node" "$pin" fake-count.node
check "a description cannot fake a timestamp" 1 \
	"fake-timestamp.node carries no verified timestamp" "$pin" fake-timestamp.node
check "a description cannot fake the signer" 1 \
	"fake-subject.node was not signed by CN=ngrok, Inc." "$pin" fake-subject.node
check "one bad module among good ones fails" 1 \
	"unsigned.node failed Authenticode verification" "$pin" good.node unsigned.node good.node
check "a module that does not exist fails" 1 \
	"missing.node failed Authenticode verification" "$pin" good.node missing.node
check "a pin of two lines does not admit a second signer" 1 \
	"WINDOWS_EXPECTED_SUBJECT must be one line" "$pin"$'\nCN=Someone Else' wrong-subject.node
check "a missing WINDOWS_EXPECTED_SUBJECT fails" 1 \
	"WINDOWS_EXPECTED_SUBJECT is not set" "" good.node
# ...before verifying anything, rather than failing later for another reason.
if grep -qF "osslsigncode verify" "$work/case.log"; then
	echo "FAIL a missing WINDOWS_EXPECTED_SUBJECT stops before verifying" >&2
	failures=$((failures + 1))
else
	echo "ok   a missing WINDOWS_EXPECTED_SUBJECT stops before verifying"
fi

# The signature's size is budgeted in the plan at under 16 KiB per module.
# This chain is shorter than DigiCert's, so it bounds only gross growth.
growth=$(($(wc -c <good.node) - $(wc -c <unsigned.node)))
if [ "$growth" -lt 16384 ]; then
	echo "ok   signing adds under 16 KiB ($growth bytes)"
else
	echo "FAIL signing adds $growth bytes, over the 16 KiB budget" >&2
	failures=$((failures + 1))
fi

[ "$failures" -eq 0 ]
