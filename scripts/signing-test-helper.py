"""Stand-ins for test-windows-signing.sh, which must not reach the network or
need a Windows build.

  python3 -I signing-test-helper.py pe <out>
      Writes the smallest PE32+ image osslsigncode will sign: headers and
      an empty data directory, no sections. Stands in for a built .node.

  python3 -I signing-test-helper.py tsa <openssl ts config> <work dir>
      Serves RFC 3161 timestamps on 127.0.0.1, standing in for DigiCert's
      TSA: each POSTed query is answered by `openssl ts -reply`, signed by
      the test's own TSA certificate. Prints its port once listening.
"""

import http.server
import os
import struct
import subprocess
import sys
import tempfile


def write_pe(out):
    file_alignment = 0x200
    dos = bytearray(0x40)
    dos[0:2] = b"MZ"
    struct.pack_into("<I", dos, 0x3C, len(dos))  # e_lfanew

    optional = bytearray(0xF0)  # PE32+ with 16 data directories
    struct.pack_into("<H", optional, 0, 0x20B)  # magic
    struct.pack_into("<Q", optional, 24, 0x180000000)  # ImageBase
    struct.pack_into("<I", optional, 32, 0x1000)  # SectionAlignment
    struct.pack_into("<I", optional, 36, file_alignment)  # FileAlignment
    struct.pack_into("<H", optional, 40, 6)  # MajorOperatingSystemVersion
    struct.pack_into("<H", optional, 48, 6)  # MajorSubsystemVersion
    struct.pack_into("<I", optional, 56, 0x1000)  # SizeOfImage
    struct.pack_into("<I", optional, 60, file_alignment)  # SizeOfHeaders
    struct.pack_into("<H", optional, 68, 3)  # Subsystem: console
    struct.pack_into("<I", optional, 108, 16)  # NumberOfRvaAndSizes

    coff = struct.pack(
        "<HHIIIHH",
        0x8664,  # Machine: x64
        0,  # NumberOfSections
        0, 0, 0,
        len(optional),
        0x2022,  # Characteristics: executable, large address aware, DLL
    )
    image = bytes(dos) + b"PE\0\0" + coff + bytes(optional)
    image += bytes(file_alignment - len(image))
    with open(out, "wb") as f:
        f.write(image)


def serve_tsa(config, work_dir):
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            query = self.rfile.read(int(self.headers["Content-Length"]))
            with tempfile.TemporaryDirectory(dir=work_dir) as tmp:
                query_path = os.path.join(tmp, "query.tsq")
                reply_path = os.path.join(tmp, "reply.tsr")
                with open(query_path, "wb") as f:
                    f.write(query)
                subprocess.run(
                    ["openssl", "ts", "-reply", "-config", config,
                     "-queryfile", query_path, "-out", reply_path],
                    check=True, capture_output=True,
                )
                with open(reply_path, "rb") as f:
                    reply = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "application/timestamp-reply")
            self.send_header("Content-Length", str(len(reply)))
            self.end_headers()
            self.wfile.write(reply)

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    print(server.server_address[1], flush=True)
    server.serve_forever()


if sys.argv[1] == "pe":
    write_pe(sys.argv[2])
elif sys.argv[1] == "tsa":
    serve_tsa(sys.argv[2], sys.argv[3])
else:
    sys.exit("usage: signing-test-helper.py pe <out> | tsa <config> <work dir>")
