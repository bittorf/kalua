BEGIN {
	FS = "\t"
	err_count = 0
	scope_n = 0
	cand_total = 0

	kkinds[1] = "assign"
	kkinds[2] = "for"
	kkinds[3] = "read"
	kkinds[4] = "export"
	kkinds[5] = "env"

	split("IFS PATH HOME PWD OLDPWD PPID RANDOM SECONDS LINENO OPTIND OPTARG REPLY HOSTNAME TMPDIR PS1 PS2 PS4 SHELL USER TERM TZ LANG LC_ALL ENV _ EUID UID SHLVL LOGNAME MAIL", sp, " ")
	for (i in sp) special[sp[i]] = 1

	if (allowfile != "") {
		while ((getline ln < allowfile) > 0) {
			sub(/#.*/, "", ln)
			sub(/^[ \t\r]+/, "", ln)
			sub(/[ \t\r]+$/, "", ln)
			if (ln == "") continue
			p = index(ln, ":")
			if (p > 0)
				allow_file[normfile(substr(ln, 1, p - 1)) SUBSEP substr(ln, p + 1)] = 1
			else
				allow_global[ln] = 1
		}
		close(allowfile)
	}
}

function normfile(f) {
	while (substr(f, 1, 2) == "./")
		f = substr(f, 3)
	return f
}

function is_special(n) {
	if (n in special) return 1
	if (n ~ /^LC_[A-Z0-9_]+$/) return 1
	return 0
}

function allowed(file, n) {
	return (n in allow_global) || ((normfile(file) SUBSEP n) in allow_file) || is_special(n)
}

function strip_scope(s,    i) {
	for (i = length(s); i >= 1; i--)
		if (substr(s, i, 1) == ">") return substr(s, 1, i - 1)
	return ""
}

function root_scope(s,    p) {
	p = index(s, ">")
	if (p == 0) return s
	return substr(s, 1, p - 1)
}

function reg_scope(file, scope,    sk) {
	sk = file SUBSEP scope
	if (!(sk in scope_seen)) {
		scope_seen[sk] = 1
		scope_file[sk] = file
		scope_name[sk] = scope
		scope_keys[++scope_n] = sk
	}
	return sk
}

function add_event(file, scope, kind, name, line, col,    sk, ek, nk) {
	sk = reg_scope(file, scope)
	ek = kind SUBSEP sk SUBSEP name
	if (!(ek in ev_seen)) {
		ev_seen[ek] = 1
		ev_line[ek] = line
		ev_col[ek] = col
		nk = kind SUBSEP sk
		if (!((nk SUBSEP name) in name_seen)) {
			name_seen[nk SUBSEP name] = 1
			names_list[nk] = names_list[nk] (names_list[nk] == "" ? "" : " ") name
		}
	}
}

function is_local(file, scope, n,    s) {
	s = scope
	while (s != "" && s != "[FILE]") {
		if ((file SUBSEP s SUBSEP n) in loc_def) return 1
		s = strip_scope(s)
	}
	return 0
}

function report(file, line, col, scope, msg) {
	if (scope == "[FILE]")
		printf "%s:%s:%s: top-level: %s\n", file, line, col, msg
	else
		printf "%s:%s:%s: function '%s': %s\n", file, line, col, scope, msg
	err_count++
}

function note_global_scope(name, file, scope,    root, k) {
	root = root_scope(scope)
	k = name SUBSEP file SUBSEP root
	if (!(k in nloc_seen)) {
		nloc_seen[k] = 1
		nloc_count[name]++
	}
}

function add_candidate(kind, file, scope, name, sk,    root, ck) {
	root = root_scope(scope)
	ck = name SUBSEP file SUBSEP root
	if (!(ck in cand_seen)) {
		cand_seen[ck] = 1
		cand_list[++cand_total] = ck
		cand_name[ck] = name
		cand_file[ck] = file
		cand_root[ck] = root
		cand_scope[ck] = root
		cand_line[ck] = ev_line[kind SUBSEP sk SUBSEP name]
		cand_col[ck] = ev_col[kind SUBSEP sk SUBSEP name]
	}
}

{
	file = $1
	scope = $2
	kind = $3
	name = $4
	line = $5
	col = $6
	extra = $7

	if (kind == "func") {
		reg_scope(file, scope)
		func_start[file SUBSEP scope] = line
		func_end[file SUBSEP scope] = extra
		next
	}

	if (kind == "local")
		loc_def[file SUBSEP scope SUBSEP name] = 1

	if (kind == "assign" || kind == "for" || kind == "read")
		assigned_scope[file SUBSEP scope SUBSEP name] = 1

	add_event(file, scope, kind, name, line, col)
}

END {
	for (si = 1; si <= scope_n; si++) {
		sk = scope_keys[si]
		file = scope_file[sk]
		scope = scope_name[sk]

		nl = split(names_list["local" SUBSEP sk], arr, " ")
		for (i = 1; i <= nl; i++) {
			n = arr[i]
			if (n == "" || allowed(file, n)) continue
			if (n !~ /^[a-z_][a-z0-9_]*$/) {
				report(file, ev_line["local" SUBSEP sk SUBSEP n], ev_col["local" SUBSEP sk SUBSEP n], scope,
					"local variable '" n "' must be lowercase [local-name]")
			}
		}

		for (ki = 1; ki <= 5; ki++) {
			kind = kkinds[ki]
			kl = split(names_list[kind SUBSEP sk], arr2, " ")
			for (i = 1; i <= kl; i++) {
				n = arr2[i]
				if (n == "" || allowed(file, n)) continue

				if (kind == "export") {
					if (n ~ /^[A-Z_][A-Z0-9_]*$/) {
						exported[n] = 1
						note_global_scope(n, file, scope)
					} else {
						report(file, ev_line[kind SUBSEP sk SUBSEP n], ev_col[kind SUBSEP sk SUBSEP n], scope,
							"exported variable '" n "' must be UPPERCASE [global-name]")
					}
					continue
				}

				if (kind == "env") {
					if (n !~ /^[A-Z_][A-Z0-9_]*$/) {
						report(file, ev_line[kind SUBSEP sk SUBSEP n], ev_col[kind SUBSEP sk SUBSEP n], scope,
							"environment variable '" n "' must be UPPERCASE [global-name]")
					}
					continue
				}

				if (is_local(file, scope, n)) continue

				if (n ~ /^[A-Z_][A-Z0-9_]*$/) {
					note_global_scope(n, file, scope)
					if (scope != "[FILE]")
						add_candidate(kind, file, scope, n, sk)
				} else if (scope == "[FILE]") {
					report(file, ev_line[kind SUBSEP sk SUBSEP n], ev_col[kind SUBSEP sk SUBSEP n], scope,
						"variable '" n "' (" kind ") must be UPPERCASE [global-name]")
				} else {
					report(file, ev_line[kind SUBSEP sk SUBSEP n], ev_col[kind SUBSEP sk SUBSEP n], scope,
						"variable '" n "' (" kind ") is neither local nor UPPERCASE - add 'local' or rename [missing-local]")
				}
			}
		}

		rl = split(names_list["ref" SUBSEP sk], arr3, " ")
		for (i = 1; i <= rl; i++) {
			n = arr3[i]
			if (n == "" || allowed(file, n) || is_local(file, scope, n)) continue
			if (n ~ /^[A-Z_][A-Z0-9_]*$/) {
				note_global_scope(n, file, scope)
			} else if (!((file SUBSEP scope SUBSEP n) in assigned_scope)) {
				report(file, ev_line["ref" SUBSEP sk SUBSEP n], ev_col["ref" SUBSEP sk SUBSEP n], scope,
					"variable '" n "' is referenced but neither local nor UPPERCASE - add 'local' or rename [global-name]")
			}
		}
	}

	active_n = 0
	for (ci = 1; ci <= cand_total; ci++) {
		ck = cand_list[ci]
		n = cand_name[ck]
		if (nloc_count[n] != 1) continue
		if (n in exported) continue
		if (allowed(cand_file[ck], n)) continue
		active_n++
		active_key[active_n] = ck
		name2key[n] = ck
	}

	if (active_n > 0 && sourcefiles != "") {
		while ((getline sfile < sourcefiles) > 0) {
			if (sfile == "") continue
			lineno = 0
			while ((getline srcline < sfile) > 0) {
				lineno++
				rest = srcline
				while (match(rest, /[A-Za-z_][A-Za-z0-9_]*/)) {
					tok = substr(rest, RSTART, RLENGTH)
					if (tok in name2key) {
						ck = name2key[tok]
						fk = cand_file[ck] SUBSEP cand_root[ck]
						if (fk in func_start) {
							st = func_start[fk]
							en = func_end[fk]
						} else {
							st = 1
							en = 0
						}
						if (!(sfile == cand_file[ck] && lineno >= st && lineno <= en))
							cand_ext[ck] = 1
					}
					rest = substr(rest, RSTART + RLENGTH)
				}
			}
			close(sfile)
		}
		close(sourcefiles)

		for (ai = 1; ai <= active_n; ai++) {
			ck = active_key[ai]
			if (!(ck in cand_ext)) {
				report(cand_file[ck], cand_line[ck], cand_col[ck], cand_scope[ck],
					"global variable '" cand_name[ck] "' is only used in this function - should be local [local-only-global]")
			}
		}
	}

	exit (err_count > 0 ? 1 : 0)
}
