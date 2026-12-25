# The report of bin/secret-audit, which runs it as
#
#   ORG=<organisation> TODAY=<YYYY-MM-DD> FACTS=<facts> awk -f secret-audit.awk <facts> <record file>...
#
# and, to check a date before any call, as MODE=date DATE=<date> awk -f
# secret-audit.awk, which exits 0 only for a calendar date as YYYY-MM-DD.
#
# The facts are tab-separated lines that bin/secret-audit writes from GitHub's
# answers: repo <name> <visibility>; set <place> <name> <last set> <visibility>
# <call>; sel <organisation place> <name> <repository>; unread <call> <why>
# [<place>]; records <n> <repo|file> <label>, for the record file rec.<n>;
# norecords <repository>, whose secrets.toml could not be read; and
# selunread <organisation place> <name>, whose selected list could not be read. A place
# in unread ending in / stands for every place under it.
#
# The record reader is a small reader of a subset of TOML: comments, blank
# lines, schema = "trew/secrets/v1" before the first record, the headers
# [[secret]], [secret.scope] and [secret.lifecycle], and single-line
# key = value lines whose value is a string with no backslash, a whole number,
# or an array of such strings on one line. It refuses any other line, naming
# it, and refuses a file with no schema line, such as an empty file. A full
# record needs every key trew requires, rotate_days and rotate too unless
# access is "none", and an expires that is "never" or a calendar date. A
# pointer record holds only name, read_by and record, and must name an
# unarchived repository of the organisation. A file whose records cannot be
# read counts for nothing, and its repository prints no unrecorded finding.

function shown(t,    o, i, c) {
  o = ""
  for (i = 1; i <= length(t); i++) {
    c = substr(t, i, 1)
    if (c in control) o = o control[c]
    else if (c == "\\") o = o "\\\\"
    else o = o c
  }
  return o
}
function low(s) { return tolower(s) }
function unread(text) { printf "secret-audit: %s\n", shown(text) > "/dev/stderr"; bad = 1 }
function finding(text) { print shown(text); found = 1 }
# isdate(text) is 1 for a calendar date as YYYY-MM-DD.
function isdate(d,    y, m, dd, dim) {
  if (d !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) return 0
  y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0; dd = substr(d, 9, 2) + 0
  if (m < 1 || m > 12 || dd < 1) return 0
  dim = substr("312831303130313130313031", 2 * m - 1, 2) + 0
  if (m == 2 && y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) dim = 29
  return dd <= dim
}
# day(YYYY-MM-DD) counts days from a fixed origin, from the date's numbers.
function day(d,    y, m) {
  y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0
  if (m <= 2) { y--; m += 12 }
  return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + substr(d, 9, 2)
}
function inlist(l, item,    a, i, m) {
  m = split(l, a, SUBSEP)
  for (i = 1; i <= m; i++) if (low(a[i]) == item) return 1
  return 0
}
# list(array text) returns the strings of a one-line TOML array, joined by SUBSEP.
function list(a,    out, sep) {
  out = ""; sep = ""
  while (match(a, /"[^"]*"/)) {
    out = out sep substr(a, RSTART + 1, RLENGTH - 2); sep = SUBSEP
    a = substr(a, RSTART + RLENGTH)
  }
  return out
}
# owner(file) is the repository whose secrets.toml the file is, or "".
function owner(f,    lp) {
  if (rkind[f] != "repo") return ""
  split(rlabel[f], lp, "/")
  return low(lp[2])
}
function setbad(f) {
  if (f == file) fbad = 1
  filebad[f] = 1
  if (owner(f) != "") norec[owner(f)] = 1
}
function linefail() { unread(rlabel[file] ":" FNR ": cannot read this line"); setbad(file) }
function recfail(r, msg) { unread(rlabel[file] ":" rline[r] ": " msg); setbad(file) }
function noschema(f) { unread(rlabel[f] ": has no line schema = \"trew/secrets/v1\""); setbad(f) }
# endfile checks the records of the file just read.
function endfile(    r, k, i, miss, key) {
  if (file == "" || fbad) return
  if (!schema) return noschema(file)
  for (r = fstart; r <= nrec; r++) {
    if (!((r, "name") in rf) || rf[r, "name"] !~ /^[A-Za-z_][A-Za-z0-9_]*$/)
      return recfail(r, "a record needs a name of letters, digits and underscores")
    k = low(rf[r, "name"])
    if ((file, k) in named) return recfail(r, "the name " rf[r, "name"] " is recorded twice")
    named[file, k] = 1
    if ((r, "record") in rf) {
      if (rf[r, "record"] !~ /^[A-Za-z0-9][A-Za-z0-9-]*\/[A-Za-z0-9._-]+$/)
        return recfail(r, "the record of " rf[r, "name"] " points to no <owner>/<repo>")
      for (key in keytype)
        if (key != "name" && key != "read_by" && key != "record" && (r, key) in rf)
          return recfail(r, "the pointer record of " rf[r, "name"] " holds more than name, read_by and record")
      continue
    }
    miss = ""
    for (i = 1; i in need; i++)
      if (!((r, need[i]) in rf) && (i <= nalways || rf[r, "scope.access"] != "none")) {
        key = need[i]; sub(/.*\./, "", key); miss = miss (miss == "" ? "" : ", ") key
      }
    if (miss != "") return recfail(r, "the record of " rf[r, "name"] " lacks " miss)
    if (rf[r, "lifecycle.expires"] != "never" && !isdate(rf[r, "lifecycle.expires"]))
      return recfail(r, "the record of " rf[r, "name"] " expires neither never nor on a calendar date as YYYY-MM-DD")
  }
}
# sees(set key, repository) is 1 when the repository can read that secret.
function sees(k, repo,    kk, p, v) {
  split(k, kk, SUBSEP)
  if (split(kk[1], p, "/") != 3) return p[3] == repo
  v = svis[k]
  if (v == "all") return 1
  if (v == "private") return repovis[repo] == "private" || repovis[repo] == "internal"
  return (k, repo) in sel
}
# judge(record, set key) reports wider visibility and an overdue rotation.
function judge(r, k,    extra, i, age) {
  extra = ""
  for (i = 1; i <= nrepo; i++)
    if (sees(k, low(reporder[i])) && !inlist(rf[r, "scope.visible_to"], low(reporder[i])))
      extra = extra reporder[i] ", "
  if (extra != "")
    finding("wider: " splace[k] " " sname[k] " is visible to " extra "which the record in " rlabel[rfile[r]] " leaves out of visible_to")
  if (rf[r, "scope.access"] == "none" || !isdate(sdate[k])) return
  age = day(today) - day(sdate[k])
  if (age > rf[r, "lifecycle.rotate_days"] + 0)
    finding("rotation due: " splace[k] " " sname[k] ", last set " sdate[k] ", " age " days ago; " rlabel[rfile[r]] " sets rotate_days = " rf[r, "lifecycle.rotate_days"])
}
# gone(place) is 1 when a call that lists that place could not be read.
function gone(s,    p) {
  if (s in unreadplace) return 1
  for (p in unreadplace) if (p ~ /\/$/ && index(s, p) == 1) return 1
  return 0
}
# unsure(set key, repository) is 1 when whether the repository can see that
# organisation secret could not be read.
function unsure(k, repo,    kk, p, v) {
  split(k, kk, SUBSEP)
  if (split(kk[1], p, "/") != 3) return 0
  v = svis[k]
  if (v != "all" && v != "private" && v != "selected") return 1
  if (v == "selected") return k in selunread
  return v == "private" && repo in vismissing
}
# heldback(set key) is 1 when a repository whose records could not be read
# could hold the record of that secret.
function heldback(k,    kk, p, r) {
  split(k, kk, SUBSEP)
  if (split(kk[1], p, "/") != 3) return p[3] in norec
  for (r in norec) if (sees(k, r)) return 1
  return 0
}
BEGIN {
  if (ENVIRON["MODE"] == "date") { datemode = 1; exit isdate(ENVIRON["DATE"]) ? 0 : 1 }
  FS = "\n"
  org = ENVIRON["ORG"]; today = ENVIRON["TODAY"]; factsfile = ENVIRON["FACTS"]
  repocall = "orgs/" org "/repos?type=all"
  for (i = 1; i < 32; i++) control[sprintf("%c", i)] = sprintf("\\u%04x", i)
  control[sprintf("%c", 127)] = "\\u007f"
  split("name s reason s read_by a record s scope.access s scope.stores a scope.visible_to a scope.read_by a " \
    "lifecycle.owner s lifecycle.source s lifecycle.expires s lifecycle.rotate_days n lifecycle.rotate s " \
    "lifecycle.person_step s lifecycle.revoke s lifecycle.remove_when s", kt, " ")
  for (i = 1; i in kt; i += 2) keytype[kt[i]] = kt[i + 1]
  # need[1..nalways] every full record needs; the rest, one that gives access.
  nalways = split("reason scope.access scope.stores scope.visible_to scope.read_by lifecycle.owner " \
    "lifecycle.source lifecycle.expires lifecycle.revoke lifecycle.remove_when", need, " ")
  need[nalways + 1] = "lifecycle.rotate_days"; need[nalways + 2] = "lifecycle.rotate"
}
FILENAME == factsfile {
  split($0, f, "\t")
  if (f[1] == "repo") {
    reporder[++nrepo] = f[2]; repos[low(f[2])] = 1; repovis[low(f[2])] = f[3]
    if (f[3] != "public" && f[3] != "private" && f[3] != "internal") {
      vismissing[low(f[2])] = 1
      unread("could not read " repocall ": " f[2] " has no visibility public, private or internal")
    }
  }
  else if (f[1] == "set") {
    k = low(f[2]) SUBSEP low(f[3])
    if (!(k in isset)) setk[++nset] = k
    isset[k] = 1; splace[k] = f[2]; sname[k] = f[3]; sdate[k] = substr(f[4], 1, 10); svis[k] = f[5]
    if (!isdate(sdate[k]) || (length(f[4]) > 10 && substr(f[4], 11, 1) != "T"))
      unread("could not read " f[6] ": " f[2] " " f[3] " has no last-set date")
    if (split(f[2], p, "/") == 3 && f[5] != "all" && f[5] != "private" && f[5] != "selected")
      unread("could not read " f[6] ": " f[2] " " f[3] " has no visibility all, private or selected")
  }
  else if (f[1] == "sel") sel[low(f[2]), low(f[3]), low(f[4])] = 1
  else if (f[1] == "unread") { unread("could not read " f[2] ": " f[3]); if (f[4] != "") unreadplace[low(f[4])] = 1 }
  else if (f[1] == "records") { rkind[f[2]] = f[3]; rlabel[f[2]] = f[4] }
  else if (f[1] == "norecords") norec[low(f[2])] = 1
  else if (f[1] == "selunread") selunread[low(f[2]), low(f[3])] = 1
  next
}
FNR == 1 {
  endfile()
  file = FILENAME; sub(/.*\/rec\./, "", file); seen[file] = 1
  section = ""; schema = 0; cur = 0; fbad = 0; fstart = nrec + 1
}
fbad { next }
/^[ \t]*(#.*)?$/ { next }
/^\[\[secret\]\][ \t]*(#.*)?$/ { cur = ++nrec; rfile[cur] = file; rline[cur] = FNR; section = ""; next }
/^\[secret\.(scope|lifecycle)\][ \t]*(#.*)?$/ {
  section = ($0 ~ /scope/) ? "scope" : "lifecycle"
  if (!cur || (cur, "table." section) in rf) { linefail(); next }
  rf[cur, "table." section] = 1
  next
}
{
  if (!match($0, /^[a-z_]+ = /)) { linefail(); next }
  key = substr($0, 1, RLENGTH - 3); rest = substr($0, RLENGTH + 1)
  if (match(rest, /^"[^"\\]*"/)) { type = "s"; val = substr(rest, 2, RLENGTH - 2) }
  else if (match(rest, /^[0-9]+/)) { type = "n"; val = substr(rest, 1, RLENGTH) }
  else if (match(rest, /^\[[ \t]*("[^"\\]*"[ \t]*,[ \t]*)*("[^"\\]*"[ \t]*)?\]/)) { type = "a"; val = substr(rest, 1, RLENGTH) }
  else { linefail(); next }
  if (substr(rest, RLENGTH + 1) !~ /^[ \t]*(#.*)?$/) { linefail(); next }
  if (type == "a") val = list(val)
  key = (section == "" ? "" : section ".") key
  if (!cur) {
    if (key == "schema" && type == "s" && val == "trew/secrets/v1" && !schema) schema = 1
    else linefail()
    next
  }
  if (!(key in keytype) || keytype[key] != type || (cur, key) in rf) { linefail(); next }
  rf[cur, key] = val
}
END {
  if (datemode) exit isdate(ENVIRON["DATE"]) ? 0 : 1
  endfile()
  for (n in rlabel) if (!(n in seen)) noschema(n)
  pre = "github/" low(org) "/"
  # Each full record's places: a place it may record holds it, a place it
  # may not is misplaced, and a recorded place where nothing is set is not set.
  for (r = 1; r <= nrec; r++) {
    if (filebad[rfile[r]] || (r, "record") in rf) continue
    lab = rlabel[rfile[r]]; nm = rf[r, "name"]; own = owner(rfile[r])
    m = split(rf[r, "scope.stores"], st, SUBSEP)
    for (j = 1; j <= m; j++) {
      s = low(st[j]); k = s SUBSEP low(nm)
      if (index(s, pre) != 1 || (r, s) in did) continue
      did[r, s] = 1
      parts = split(s, p, "/")
      if (own != "" && parts >= 4 && p[3] != own) {
        finding("misplaced: " lab " records " nm " in " st[j] ", a place of another repository")
        continue
      }
      if (own != "" && parts == 3 && k in isset && !sees(k, own) && unsure(k, own)) {
        maybe[k] = 1
        continue
      }
      if (own != "" && parts == 3 && k in isset && !sees(k, own)) {
        finding("misplaced: " lab " records " nm " in " st[j] ", which " own " cannot see")
        continue
      }
      if (k in isset) holders[k] = holders[k] " " r
      else if (!gone(s)) finding("not set: " lab " records " nm " in " st[j] ", where GitHub lists no such secret")
    }
    e = rf[r, "lifecycle.expires"]
    if (e == "never") continue
    left = day(e) - day(today)
    if (left < 0) finding("expired: " lab " " nm " expired " e)
    else if (left <= 21) finding("expires: " lab " " nm " expires " e ", in " left " days")
  }
  for (i = 1; i <= nset; i++) {
    k = setk[i]; split(k, kk, SUBSEP)
    m = split(holders[k], h, " ")
    if (m == 0 && !heldback(k) && !(k in maybe))
      finding("unrecorded: " splace[k] " " sname[k] ", last set " sdate[k] ": no record lists this place")
    if (m >= 2)
      finding("twice: " splace[k] " " sname[k] " has full records in " rlabel[rfile[h[1]]] " and " rlabel[rfile[h[2]]])
    for (j = 1; j <= m; j++) judge(h[j], k)
    if (split(kk[1], p, "/") >= 4) {
      o = "github/" low(org) "/" (p[4] == "dependabot" ? "dependabot" : "actions") SUBSEP kk[2]
      if (o in isset && sees(o, p[3]))
        finding("hides: " splace[k] " " sname[k] " hides " splace[o] " " sname[o])
    }
  }
  for (r = 1; r <= nrec; r++) {
    if (filebad[rfile[r]] || !((r, "record") in rf)) continue
    lab = rlabel[rfile[r]]; nm = rf[r, "name"]; t = rf[r, "record"]; split(t, tp, "/")
    if (low(tp[1]) != low(org) || !(low(tp[2]) in repos)) {
      unread(lab ": the record of " nm " points to " t ", which is not an unarchived repository of " org)
      continue
    }
    if (low(tp[2]) in norec) continue
    hit = 0
    for (j = 1; j <= nrec; j++)
      if (!filebad[rfile[j]] && !((j, "record") in rf) && low(rf[j, "name"]) == low(nm) && owner(rfile[j]) == low(tp[2])) hit = 1
    if (!hit) finding("pointer: " lab " " nm " points to " t ", which holds no full record of it")
  }
  exit bad ? 2 : found ? 1 : 0
}
