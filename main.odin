package main

import "core:c"
import "core:strings"
import "core:fmt"
import "core:c/libc"
import "core:os"

RED    :: "\x1b[31m"
GREEN  :: "\x1b[32m"
YELLOW :: "\x1b[33m"
CYAN   :: "\x1b[36m"
RESET  :: "\x1b[0m"

when ODIN_OS == .Linux do foreign import readline_lib "system:readline"
when ODIN_OS == .Linux do foreign import gmp_lib      "system:gmp"

foreign readline_lib {
    readline      :: proc(prompt: cstring) -> cstring ---
    add_history   :: proc(line: cstring) ---
    read_history  :: proc(filename: cstring) -> c.int ---
    write_history :: proc(filename: cstring) -> c.int ---
}

Mpz :: struct {
    _mp_alloc: c.int,
    _mp_size:  c.int,
    _mp_d:     rawptr,
}

Mpq :: struct {
    _mp_num: Mpz,
    _mp_den: Mpz,
}

foreign gmp_lib {
    __gmpz_init          :: proc(x: ^Mpz) ---
    __gmpz_clear         :: proc(x: ^Mpz) ---
    __gmpz_get_str       :: proc(str: cstring, base: c.int, op: ^Mpz) -> cstring ---
    __gmpz_pow_ui        :: proc(rop: ^Mpz, base: ^Mpz, exp: c.ulong) ---
    __gmpz_get_ui        :: proc(op: ^Mpz) -> c.ulong ---
    __gmpz_cmp_ui        :: proc(op: ^Mpz, ui: c.ulong) -> c.int ---
    __gmpz_set_ui        :: proc(rop: ^Mpz, ui: c.ulong) ---
    __gmpz_set           :: proc(rop, op: ^Mpz) ---
    __gmpz_abs           :: proc(rop, op: ^Mpz) ---
    __gmpz_tdiv_qr       :: proc(q, r, n, d: ^Mpz) ---
    __gmpz_mul_ui        :: proc(rop, op: ^Mpz, ui: c.ulong) ---

    __gmpq_init          :: proc(x: ^Mpq) ---
    __gmpq_clear         :: proc(x: ^Mpq) ---
    __gmpq_set_str       :: proc(rop: ^Mpq, str: cstring, base: c.int) -> c.int ---
    __gmpq_add           :: proc(rop, op1, op2: ^Mpq) ---
    __gmpq_sub           :: proc(rop, op1, op2: ^Mpq) ---
    __gmpq_mul           :: proc(rop, op1, op2: ^Mpq) ---
    __gmpq_div           :: proc(rop, op1, op2: ^Mpq) ---
    __gmpq_get_str       :: proc(str: cstring, base: c.int, op: ^Mpq) -> cstring ---
    __gmpq_canonicalize  :: proc(op: ^Mpq) ---
    __gmpq_neg           :: proc(rop: ^Mpq, op: ^Mpq) ---
    __gmpq_set_ui        :: proc(rop: ^Mpq, num: c.ulong, den: c.ulong) ---
    __gmpq_set_num       :: proc(rop: ^Mpq, num: ^Mpz) ---
    __gmpq_set_den       :: proc(rop: ^Mpq, den: ^Mpz) ---
}

mpz_new :: proc() -> ^Mpz { m := new(Mpz); __gmpz_init(m); return m }
mpz_del :: proc(m: ^Mpz)  { __gmpz_clear(m); free(m) }
mpq_new :: proc() -> ^Mpq { m := new(Mpq); __gmpq_init(m); return m }
mpq_del :: proc(m: ^Mpq)  { __gmpq_clear(m); free(m) }

is_integer :: proc(m: ^Mpq) -> bool {
    return __gmpz_cmp_ui(&m._mp_den, 1) == 0
}

decimal_to_ratio :: proc(s: string) -> string {
    dot := -1
    for i in 0..<len(s) { if s[i] == '.' { dot = i; break } }
    if dot == -1 { return s }

    decimals := len(s) - dot - 1
    num_str  := strings.concatenate({s[:dot], s[dot+1:]})

    b := strings.builder_make()
    strings.write_string(&b, num_str)
    strings.write_byte(&b, '/')
    strings.write_byte(&b, '1')
    for _ in 0..<decimals { strings.write_byte(&b, '0') }
    delete(num_str)
    return strings.to_string(b)
}

mpq_pow :: proc(base: ^Mpq, exp_q: ^Mpq) -> (^Mpq, bool) {
    if !is_integer(exp_q) {
        fmt.printf(RED + "error: exponent must be an integer" + RESET + "\n")
        return nil, false
    }

    neg  := exp_q._mp_num._mp_size < 0
    zero := exp_q._mp_num._mp_size == 0

    result := mpq_new()
    if zero { __gmpq_set_ui(result, 1, 1); return result, true }

    e := __gmpz_get_ui(&exp_q._mp_num)

    new_num := mpz_new(); defer mpz_del(new_num)
    new_den := mpz_new(); defer mpz_del(new_den)

    b_num := &base._mp_den if neg else &base._mp_num
    b_den := &base._mp_num if neg else &base._mp_den

    __gmpz_pow_ui(new_num, b_num, e)
    __gmpz_pow_ui(new_den, b_den, e)
    __gmpq_set_num(result, new_num)
    __gmpq_set_den(result, new_den)
    __gmpq_canonicalize(result)
    return result, true
}

DECIMAL_PREC :: 20

mpq_to_decimal :: proc(m: ^Mpq) -> string {
    if is_integer(m) {
        raw := __gmpz_get_str(nil, 10, &m._mp_num)
        s := fmt.tprintf("%s", raw)
        libc.free(rawptr(raw))
        return s
    }

    neg := m._mp_num._mp_size < 0

    num := mpz_new(); defer mpz_del(num)
    den := mpz_new(); defer mpz_del(den)
    __gmpz_abs(num, &m._mp_num)
    __gmpz_set(den, &m._mp_den)

    quot := mpz_new(); defer mpz_del(quot)
    rem  := mpz_new(); defer mpz_del(rem)
    __gmpz_tdiv_qr(quot, rem, num, den)

    int_raw := __gmpz_get_str(nil, 10, quot)
    int_str := fmt.tprintf("%s", int_raw)
    libc.free(rawptr(int_raw))

    b := strings.builder_make()
    if neg { strings.write_byte(&b, '-') }
    strings.write_string(&b, int_str)
    strings.write_byte(&b, '.')

    for _ in 0..<DECIMAL_PREC {
        __gmpz_mul_ui(rem, rem, 10)
        __gmpz_tdiv_qr(quot, rem, rem, den)
        digit_raw := __gmpz_get_str(nil, 10, quot)
        strings.write_string(&b, string(digit_raw))
        libc.free(rawptr(digit_raw))
    }

    s := strings.to_string(b)
    end := len(s)
    for end > 0 && s[end-1] == '0' { end -= 1 }
    if end > 0 && s[end-1] == '.' { end += 1 }
    return s[:end]
}

TokenKind :: enum {
    NUMBER, IDENT,
    PLUSES, MINUS, ASTERIX, SLASH, POWER,
    LPARENT, RPARENT, COMMA,
    EOF,
}

Token :: struct { kind: TokenKind, name: string, pos: uint }

Lexer :: struct { src: string, pos: uint }

lexer_peek    :: proc(l: ^Lexer) -> u8 { return l.src[l.pos] if l.pos < len(l.src) else 0 }
lexer_advance :: proc(l: ^Lexer) -> u8 { c := l.src[l.pos]; l.pos += 1; return c }

skip_ws :: proc(l: ^Lexer) {
    for l.pos < len(l.src) && libc.isspace(i32(lexer_peek(l))) != 0 { lexer_advance(l) }
}

kind_name :: proc(k: TokenKind) -> string {
    switch k {
    case .NUMBER:  return "NUMBER"
    case .IDENT:   return "IDENT"
    case .PLUSES:  return "+"
    case .MINUS:   return "-"
    case .ASTERIX: return "*"
    case .SLASH:   return "/"
    case .POWER:   return "**"
    case .LPARENT: return "("
    case .RPARENT: return ")"
    case .COMMA:   return ","
    case .EOF:     return "EOF"
    }
    return "?"
}

next_token :: proc(l: ^Lexer) -> Token {
    skip_ws(l)
    if l.pos >= len(l.src) { return Token{kind = .EOF, pos = l.pos} }

    c := lexer_peek(l)
    p := l.pos

    switch c {
    case '+': lexer_advance(l); return Token{kind = .PLUSES,  pos = p}
    case '-': lexer_advance(l); return Token{kind = .MINUS,   pos = p}
    case '/': lexer_advance(l); return Token{kind = .SLASH,   pos = p}
    case '(': lexer_advance(l); return Token{kind = .LPARENT, pos = p}
    case ')': lexer_advance(l); return Token{kind = .RPARENT, pos = p}
    case ',': lexer_advance(l); return Token{kind = .COMMA,   pos = p}
    case '*':
        lexer_advance(l)
        if lexer_peek(l) == '*' { lexer_advance(l); return Token{kind = .POWER,   pos = p} }
        return Token{kind = .ASTERIX, pos = p}
    }

    if c == '0' && l.pos+1 < len(l.src) && (l.src[l.pos+1] == 'x' || l.src[l.pos+1] == 'X') {
        lexer_advance(l); lexer_advance(l)
        for libc.isxdigit(i32(lexer_peek(l))) != 0 { lexer_advance(l) }
        return Token{kind = .NUMBER, pos = p, name = l.src[p:l.pos]}
    }

    if libc.isdigit(i32(c)) != 0 {
        for libc.isdigit(i32(lexer_peek(l))) != 0 { lexer_advance(l) }
        if lexer_peek(l) == '.' && l.pos+1 < len(l.src) && libc.isdigit(i32(l.src[l.pos+1])) != 0 {
            lexer_advance(l)
            for libc.isdigit(i32(lexer_peek(l))) != 0 { lexer_advance(l) }
        }
        return Token{kind = .NUMBER, pos = p, name = l.src[p:l.pos]}
    }

    if libc.isalpha(i32(c)) != 0 || c == '_' {
        for { ch := lexer_peek(l); if libc.isalnum(i32(ch)) != 0 || ch == '_' { lexer_advance(l) } else { break } }
        return Token{kind = .IDENT, pos = p, name = l.src[p:l.pos]}
    }

    lexer_advance(l)
    return Token{kind = .EOF, pos = p}
}

Binaryop :: enum { ADD, SUB, MUL, DIV, POW }

Node :: union { ^NumberNode, ^UnaryNode, ^BinaryNode, ^FuncCallNode }

NumberNode   :: struct { value: string }
UnaryNode    :: struct { operand: Node }
BinaryNode   :: struct { op: Binaryop, left, right: Node }
FuncCallNode :: struct { name: string, args: [dynamic]Node }

node_free :: proc(n: Node) {
    switch v in n {
    case ^NumberNode:   free(v)
    case ^UnaryNode:    node_free(v.operand); free(v)
    case ^BinaryNode:   node_free(v.left); node_free(v.right); free(v)
    case ^FuncCallNode: for a in v.args { node_free(a) }; delete(v.args); free(v)
    }
}

Parser :: struct { lex: ^Lexer, cur: Token }

parser_advance :: proc(p: ^Parser) { p.cur = next_token(p.lex) }

parser_error :: proc(p: ^Parser, tk: Token, msg: string) {
    fmt.printf("%s%s%s\n", RED, msg, RESET)
    fmt.println(p.lex.src)
    pad := strings.repeat(" ", int(tk.pos)); defer delete(pad)
    fmt.printf("%s%s^%s\n", CYAN, pad, RESET)
}

parse_expr :: proc(p: ^Parser) -> (Node, bool) {
    left, ok := parse_term(p); if !ok { return nil, false }
    for p.cur.kind == .PLUSES || p.cur.kind == .MINUS {
        op := Binaryop.ADD if p.cur.kind == .PLUSES else .SUB
        parser_advance(p)
        right, ok2 := parse_term(p)
        if !ok2 { node_free(left); return nil, false }
        n := new(BinaryNode); n^ = {op, left, right}; left = n
    }
    return left, true
}

parse_term :: proc(p: ^Parser) -> (Node, bool) {
    left, ok := parse_power(p); if !ok { return nil, false }
    for p.cur.kind == .ASTERIX || p.cur.kind == .SLASH {
        op := Binaryop.MUL if p.cur.kind == .ASTERIX else .DIV
        parser_advance(p)
        right, ok2 := parse_power(p)
        if !ok2 { node_free(left); return nil, false }
        n := new(BinaryNode); n^ = {op, left, right}; left = n
    }
    return left, true
}

parse_power :: proc(p: ^Parser) -> (Node, bool) {
    base, ok := parse_unary(p); if !ok { return nil, false }
    if p.cur.kind == .POWER {
        parser_advance(p)
        exp, ok2 := parse_power(p)
        if !ok2 { node_free(base); return nil, false }
        n := new(BinaryNode); n^ = {.POW, base, exp}; return n, true
    }
    return base, true
}

parse_unary :: proc(p: ^Parser) -> (Node, bool) {
    if p.cur.kind == .MINUS {
        parser_advance(p)
        operand, ok := parse_unary(p); if !ok { return nil, false }
        n := new(UnaryNode); n.operand = operand; return n, true
    }
    return parse_primary(p)
}

parse_primary :: proc(p: ^Parser) -> (Node, bool) {
    if p.cur.kind == .NUMBER {
        n := new(NumberNode); n.value = p.cur.name
        parser_advance(p); return n, true
    }

    if p.cur.kind == .IDENT {
        name := p.cur.name; parser_advance(p)
        if p.cur.kind != .LPARENT {
            parser_error(p, p.cur, fmt.tprintf("expected '(' after '%s'", name))
            return nil, false
        }
        parser_advance(p)

        args := make([dynamic]Node)
        if p.cur.kind != .RPARENT {
            arg, ok := parse_expr(p)
            if !ok { for a in args { node_free(a) }; delete(args); return nil, false }
            append(&args, arg)
            for p.cur.kind == .COMMA {
                parser_advance(p)
                arg2, ok2 := parse_expr(p)
                if !ok2 { for a in args { node_free(a) }; delete(args); return nil, false }
                append(&args, arg2)
            }
        }

        if p.cur.kind != .RPARENT {
            parser_error(p, p.cur, "expected ')'")
            for a in args { node_free(a) }; delete(args); return nil, false
        }
        parser_advance(p)
        n := new(FuncCallNode); n^ = {name, args}; return n, true
    }

    if p.cur.kind == .LPARENT {
        parser_advance(p)
        n, ok := parse_expr(p); if !ok { return nil, false }
        if p.cur.kind != .RPARENT { parser_error(p, p.cur, "expected ')'"); node_free(n); return nil, false }
        parser_advance(p); return n, true
    }

    parser_error(p, p.cur, fmt.tprintf("unexpected token '%s'", kind_name(p.cur.kind)))
    return nil, false
}

EvalResult :: struct { val: ^Mpq, display: string }

eval :: proc(n: Node) -> (EvalResult, bool) {
    switch v in n {

    case ^NumberNode:
        s := v.value
        m := mpq_new()
        if len(s) > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X') {
            if __gmpq_set_str(m, fmt.ctprintf("%s/1", s[2:]), 16) != 0 {
                mpq_del(m); fmt.printf(RED + "error: invalid hex literal" + RESET + "\n"); return {}, false
            }
        } else if strings.contains(s, ".") {
            ratio := decimal_to_ratio(s); defer delete(ratio)
            if __gmpq_set_str(m, strings.clone_to_cstring(ratio), 10) != 0 {
                mpq_del(m); fmt.printf(RED + "error: invalid decimal" + RESET + "\n"); return {}, false
            }
        } else {
            if __gmpq_set_str(m, fmt.ctprintf("%s", s), 10) != 0 {
                mpq_del(m); fmt.printf(RED + "error: invalid number" + RESET + "\n"); return {}, false
            }
        }
        __gmpq_canonicalize(m)
        return EvalResult{val = m}, true

    case ^UnaryNode:
        r, ok := eval(v.operand); if !ok { return {}, false }
        neg := mpq_new(); __gmpq_neg(neg, r.val); mpq_del(r.val)
        return EvalResult{val = neg}, true

    case ^BinaryNode:
        l_r, ok1 := eval(v.left)
        r_r, ok2 := eval(v.right)
        if !ok1 || !ok2 {
            if ok1 { mpq_del(l_r.val) }
            if ok2 { mpq_del(r_r.val) }
            return {}, false
        }
        l, r := l_r.val, r_r.val

        if v.op == .POW {
            res, ok3 := mpq_pow(l, r)
            mpq_del(l); mpq_del(r)
            if !ok3 { return {}, false }
            return EvalResult{val = res}, true
        }

        result := mpq_new()
        switch v.op {
        case .ADD: __gmpq_add(result, l, r)
        case .SUB: __gmpq_sub(result, l, r)
        case .MUL: __gmpq_mul(result, l, r)
        case .DIV:
            if r._mp_num._mp_size == 0 {
                fmt.printf(RED + "error: division by zero" + RESET + "\n")
                mpq_del(l); mpq_del(r); mpq_del(result); return {}, false
            }
            __gmpq_div(result, l, r)
        case .POW:
        }
        __gmpq_canonicalize(result)
        mpq_del(l); mpq_del(r)
        return EvalResult{val = result}, true

    case ^FuncCallNode:
        return eval_func(v)
    }
    return {}, false
}

eval_func :: proc(fn: ^FuncCallNode) -> (EvalResult, bool) {
    one_arg :: proc(fn: ^FuncCallNode) -> (^Mpq, bool) {
        if len(fn.args) != 1 {
            fmt.printf(RED + "error: %s() takes 1 argument" + RESET + "\n", fn.name); return nil, false
        }
        r, ok := eval(fn.args[0]); if !ok { return nil, false }
        return r.val, true
    }

    switch fn.name {

    case "dec":
        val, ok := one_arg(fn); if !ok { return {}, false }
        disp := mpq_to_decimal(val)
        return EvalResult{val = val, display = disp}, true

    case "hex":
        val, ok := one_arg(fn); if !ok { return {}, false }
        if !is_integer(val) { fmt.printf(RED + "error: hex() requires an integer" + RESET + "\n"); mpq_del(val); return {}, false }
        raw := __gmpz_get_str(nil, 16, &val._mp_num)
        disp := fmt.tprintf("0x%s", raw)
        libc.free(rawptr(raw))
        return EvalResult{val = val, display = disp}, true

    case "int":
        val, ok := one_arg(fn); if !ok { return {}, false }
        if !is_integer(val) { fmt.printf(RED + "error: int() requires an integer" + RESET + "\n"); mpq_del(val); return {}, false }
        raw := __gmpz_get_str(nil, 10, &val._mp_num)
        disp := fmt.tprintf("%s", raw)
        libc.free(rawptr(raw))
        return EvalResult{val = val, display = disp}, true

    case "bin":
        val, ok := one_arg(fn); if !ok { return {}, false }
        if !is_integer(val) { fmt.printf(RED + "error: bin() requires an integer" + RESET + "\n"); mpq_del(val); return {}, false }
        raw := __gmpz_get_str(nil, 2, &val._mp_num)
        disp := fmt.tprintf("0b%s", raw)
        libc.free(rawptr(raw))
        return EvalResult{val = val, display = disp}, true

    case "exp":
        if len(fn.args) != 2 { fmt.printf(RED + "error: exp() takes 2 arguments: exp(exponent, number)" + RESET + "\n"); return {}, false }
        e_r, ok1 := eval(fn.args[0])
        n_r, ok2 := eval(fn.args[1])
        if !ok1 || !ok2 {
            if ok1 { mpq_del(e_r.val) }
            if ok2 { mpq_del(n_r.val) }
            return {}, false
        }
        if !is_integer(e_r.val) { fmt.printf(RED + "error: exp() exponent must be an integer" + RESET + "\n"); mpq_del(e_r.val); mpq_del(n_r.val); return {}, false }

        ten := mpq_new(); __gmpq_set_ui(ten, 10, 1)
        pow10, ok3 := mpq_pow(ten, e_r.val); mpq_del(ten)
        if !ok3 { mpq_del(e_r.val); mpq_del(n_r.val); return {}, false }

        mantissa := mpq_new()
        __gmpq_div(mantissa, n_r.val, pow10); __gmpq_canonicalize(mantissa); mpq_del(pow10)

        m_raw := __gmpq_get_str(nil, 10, mantissa)
        e_raw := __gmpq_get_str(nil, 10, e_r.val)
        disp  := fmt.tprintf("%s × 10^%s", m_raw, e_raw)
        libc.free(rawptr(m_raw)); libc.free(rawptr(e_raw))
        mpq_del(mantissa); mpq_del(e_r.val)

        return EvalResult{val = n_r.val, display = disp}, true

    case "frac":
        val, ok := one_arg(fn); if !ok { return {}, false }
        num_raw := __gmpz_get_str(nil, 10, &val._mp_num)
        den_raw := __gmpz_get_str(nil, 10, &val._mp_den)
        disp := fmt.tprintf("%s/%s", num_raw, den_raw)
        libc.free(rawptr(num_raw)); libc.free(rawptr(den_raw))
        return EvalResult{val = val, display = disp}, true
    }

    fmt.printf(RED + "error: unknown function '%s'" + RESET + "\n", fn.name)
    return {}, false
}

calc_line :: proc(line: string) {
    lex := Lexer{src = line}
    p   := Parser{lex = &lex}
    parser_advance(&p)

    tree, ok := parse_expr(&p)
    if !ok { return }
    defer node_free(tree)

    if p.cur.kind != .EOF {
        parser_error(&p, p.cur, "unexpected token after expression")
        return
    }

    res, eval_ok := eval(tree)
    if !eval_ok { return }
    defer mpq_del(res.val)

    if res.display != "" {
        fmt.printf(GREEN + "=> %s" + RESET + "\n", res.display)
    } else {
        fmt.printf(GREEN + "=> %s" + RESET + "\n", mpq_to_decimal(res.val))
    }
}

main :: proc() {
    history_file := fmt.ctprintf("%s/.calc_history", os.get_env_alloc("HOME", context.temp_allocator))
    read_history(history_file)

    i := 0
    for {
        line := readline(fmt.ctprintf(YELLOW + "%03d: > " + RESET, i))
        if line == nil { break }
        s := string(line)
        if s == "quit" || s == "exit" { break }
        if (^u8)(line)^ != 0 { add_history(line) }
        calc_line(s)
        i += 1
    }

    write_history(history_file)
}
