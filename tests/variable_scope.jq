def ident_re: "^[A-Za-z_][A-Za-z0-9_]*$";

def is_ident:
	if type == "string" then test(ident_re) else false end;

def lit_word:
	if type == "object" and ((.Type? // "Word") == "Word")
	   and ((.Parts? // []) | length) == 1
	   and .Parts[0].Type? == "Lit"
	then .Parts[0].Value
	else null
	end;

def word_name:
	if type == "object" and ((.Type? // "Word") == "Word")
	   and ((.Parts? // []) | length) == 1
	   and .Parts[0].Type? == "Lit"
	then .Parts[0].Value
	else null
	end;

def pos_line: (.Pos?.Line? // 0);
def pos_col: (.Pos?.Col? // 0);

def scope_str($stack):
	if ($stack | length) == 0 then "[FILE]" else ($stack | join(">")) end;

def emit($file; $stack; $kind; $name; $line; $col; $extra):
	[$file, scope_str($stack), $kind, $name, $line, $col, $extra] | @tsv;

def arith_words:
	.. | objects | select(.Type? == "Word")
	| word_name as $n
	| select($n != null and ($n | is_ident))
	| { name: $n, line: (.Pos?.Line? // 0), col: (.Pos?.Col? // 0) };

def local_events($file; $stack):
	select(.Type? == "DeclClause" and (.Variant.Value? // "") == "local")
	| (.Args? // [])[]
	| (.Name.Value? // "") as $n
	| select($n | is_ident)
	| emit($file; $stack; "local"; $n;
		(.Name.Pos?.Line? // .Pos?.Line? // 0);
		(.Name.Pos?.Col? // .Pos?.Col? // 0); 0);

def export_events($file; $stack):
	select(.Type? == "DeclClause" and (.Variant.Value? // "") != "local")
	| (.Args? // [])[]
	| (.Name.Value? // "") as $n
	| select($n | is_ident)
	| emit($file; $stack; "export"; $n;
		(.Name.Pos?.Line? // .Pos?.Line? // 0);
		(.Name.Pos?.Col? // .Pos?.Col? // 0); 0);

def assign_events($file; $stack):
	select(.Type? == "CallExpr")
	| (((.Args? // []) | length) > 0) as $is_env
	| (.Assigns? // [])[]
	| (.Name.Value? // "") as $n
	| select($n | is_ident)
	| emit($file; $stack; (if $is_env then "env" else "assign" end); $n;
		(.Name.Pos?.Line? // .Pos?.Line? // 0);
		(.Name.Pos?.Col? // .Pos?.Col? // 0); 0);

def read_vars($args):
	if ($args | length) == 0 then empty
	else
		($args[0] | lit_word) as $w
		| if $w != null and ($w | startswith("-")) then
			if $w == "-p" or $w == "-d" or $w == "-t" or $w == "-n"
			   or $w == "-N" or $w == "-u" or $w == "-i"
			then read_vars($args[2:])
			else read_vars($args[1:])
			end
		elif $w != null and ($w | is_ident) then
			{ name: $w,
			  line: ($args[0].Pos?.Line? // 0),
			  col: ($args[0].Pos?.Col? // 0) },
			read_vars($args[1:])
		else
			read_vars($args[1:])
		end
	end;

def read_events($file; $stack):
	select(.Type? == "CallExpr")
	| ((.Args? // [])[0] // null | lit_word) as $cmd
	| select($cmd == "read" or $cmd == "readarray" or $cmd == "mapfile")
	| read_vars((.Args? // [])[1:])
	| emit($file; $stack; "read"; .name; .line; .col; 0);

def for_events($file; $stack):
	select(.Type? == "ForClause" and (.Loop.Type? // "") == "WordIter")
	| (.Loop.Name.Value? // "") as $n
	| select($n | is_ident)
	| emit($file; $stack; "for"; $n;
		(.Loop.Name.Pos?.Line? // .Pos?.Line? // 0);
		(.Loop.Name.Pos?.Col? // .Pos?.Col? // 0); 0);

def param_events($file; $stack):
	select(.Type? == "ParamExp")
	| (.Param.Value? // "") as $n
	| select($n | is_ident)
	| emit($file; $stack; "ref"; $n;
		(.Param.Pos?.Line? // .Pos?.Line? // 0);
		(.Param.Pos?.Col? // .Pos?.Col? // 0); 0);

def arith_events($file; $stack):
	select(.Type? == "ArithmExp" or .Type? == "ArithmCmd")
	| (.X? // .)
	| arith_words
	| emit($file; $stack; "ref"; .name; .line; .col; 0);

def skip_key:
	. == "Pos" or . == "End" or . == "ValuePos" or . == "ValueEnd"
	or . == "OpPos" or . == "ForPos" or . == "DoPos" or . == "DonePos"
	or . == "InPos" or . == "Lbrace" or . == "Rbrace" or . == "Dollar"
	or . == "Semicolon" or . == "Left" or . == "Right";

def walk($file; $stack):
	if type == "array" then
		.[] | walk($file; $stack)
	elif type != "object" then empty
	elif (.Type? // "") == "FuncDecl" then
		(.Name.Value? // "") as $fname
		| (if $fname == "" then $stack else ($stack + [$fname]) end) as $s
		| emit($file; $s; "func"; $fname;
			(.Pos?.Line? // 0); (.Pos?.Col? // 0); (.End?.Line? // 0)),
		  (.Body? | walk($file; $s))
	else
		local_events($file; $stack),
		export_events($file; $stack),
		assign_events($file; $stack),
		read_events($file; $stack),
		for_events($file; $stack),
		param_events($file; $stack),
		arith_events($file; $stack),
		(to_entries[]
			| select(.key | skip_key | not)
			| .value
			| walk($file; $stack))
	end;

walk($file; [])
