const std = @import("std");
const util = @import("util.zig");

const Family = enum { c_like, hash, html, css, json, sql, plain };

fn family(lang: []const u8) Family {
    if (lang.len == 0) return .plain;
    if (util.eqlIgnore(lang, "py") or util.eqlIgnore(lang, "python") or util.eqlIgnore(lang, "sh") or
        util.eqlIgnore(lang, "bash") or util.eqlIgnore(lang, "zsh") or util.eqlIgnore(lang, "shell") or
        util.eqlIgnore(lang, "yaml") or util.eqlIgnore(lang, "yml") or util.eqlIgnore(lang, "toml") or
        util.eqlIgnore(lang, "rb") or util.eqlIgnore(lang, "ruby"))
        return .hash;
    if (util.eqlIgnore(lang, "html") or util.eqlIgnore(lang, "xml") or util.eqlIgnore(lang, "svg") or util.eqlIgnore(lang, "mdx"))
        return .html;
    if (util.eqlIgnore(lang, "css") or util.eqlIgnore(lang, "scss")) return .css;
    if (util.eqlIgnore(lang, "json") or util.eqlIgnore(lang, "jsonc")) return .json;
    if (util.eqlIgnore(lang, "sql")) return .sql;
    if (util.eqlIgnore(lang, "text") or util.eqlIgnore(lang, "txt") or util.eqlIgnore(lang, "plain")) return .plain;
    return .c_like;
}

fn keyword(lang: []const u8, word: []const u8) bool {
    const words: []const []const u8 = if (util.eqlIgnore(lang, "zig"))
        &.{ "const", "var", "fn", "pub", "return", "if", "else", "while", "for", "switch", "try", "catch", "defer", "errdefer", "struct", "enum", "union", "error", "anytype", "comptime", "inline", "orelse", "and", "or", "true", "false", "null", "undefined", "break", "continue", "unreachable" }
    else if (util.eqlIgnore(lang, "py") or util.eqlIgnore(lang, "python"))
        &.{ "def", "class", "return", "if", "elif", "else", "for", "while", "import", "from", "as", "try", "except", "with", "lambda", "yield", "True", "False", "None", "and", "or", "not", "in", "is", "pass", "raise", "async", "await" }
    else if (util.eqlIgnore(lang, "go"))
        &.{ "func", "package", "import", "return", "if", "else", "for", "range", "switch", "case", "var", "const", "type", "struct", "interface", "map", "go", "defer", "select", "chan", "nil", "true", "false" }
    else if (util.eqlIgnore(lang, "rs") or util.eqlIgnore(lang, "rust"))
        &.{ "fn", "let", "mut", "pub", "return", "if", "else", "while", "for", "loop", "match", "struct", "enum", "impl", "trait", "use", "mod", "const", "static", "true", "false", "self", "Self", "async", "await", "where" }
    else if (util.eqlIgnore(lang, "sql"))
        &.{ "select", "from", "where", "and", "or", "insert", "into", "values", "update", "set", "delete", "create", "table", "join", "left", "right", "on", "as", "order", "by", "group", "limit", "not", "null" }
    else if (family(lang) == .hash and !util.eqlIgnore(lang, "yaml") and !util.eqlIgnore(lang, "yml") and !util.eqlIgnore(lang, "toml"))
        &.{ "if", "then", "else", "fi", "for", "in", "do", "done", "case", "esac", "function", "return", "echo", "export", "local" }
    else
        &.{ "const", "let", "var", "function", "return", "if", "else", "for", "while", "switch", "case", "break", "continue", "new", "class", "import", "export", "from", "async", "await", "try", "catch", "throw", "typeof", "interface", "type", "extends", "true", "false", "null", "undefined", "this", "of", "in", "default", "public", "private", "protected", "static", "void" };

    const ignore = util.eqlIgnore(lang, "sql");
    for (words) |w| {
        if (util.eql(w, word) or (ignore and util.eqlIgnore(w, word))) return true;
    }
    return false;
}

pub fn highlight(gpa: std.mem.Allocator, code: []const u8, lang: []const u8) std.mem.Allocator.Error![]u8 {
    var buf: std.ArrayList(u8) = .empty;
    const fam = family(lang);
    var i: usize = 0;
    while (i < code.len) {
        if (fam == .html and util.starts(code[i..], "<!--")) {
            const stop = if (std.mem.findPos(u8, code, i + 4, "-->")) |p| @min(code.len, p + 3) else code.len;
            try span(&buf, gpa, "cm", code[i..stop]);
            i = stop;
            continue;
        }
        if ((fam == .c_like or fam == .json or fam == .css) and util.starts(code[i..], "//")) {
            const stop = std.mem.findScalarPos(u8, code, i, '\n') orelse code.len;
            try span(&buf, gpa, "cm", code[i..stop]);
            i = stop;
            continue;
        }
        if ((fam == .c_like or fam == .css or fam == .sql) and util.starts(code[i..], "/*")) {
            const stop = if (std.mem.findPos(u8, code, i + 2, "*/")) |p| @min(code.len, p + 2) else code.len;
            try span(&buf, gpa, "cm", code[i..stop]);
            i = stop;
            continue;
        }
        if (fam == .hash and code[i] == '#' and (i == 0 or code[i - 1] == '\n')) {
            const stop = std.mem.findScalarPos(u8, code, i, '\n') orelse code.len;
            try span(&buf, gpa, "cm", code[i..stop]);
            i = stop;
            continue;
        }
        if (fam == .sql and util.starts(code[i..], "--")) {
            const stop = std.mem.findScalarPos(u8, code, i, '\n') orelse code.len;
            try span(&buf, gpa, "cm", code[i..stop]);
            i = stop;
            continue;
        }
        if (code[i] == '"' or code[i] == '\'' or (code[i] == '`' and fam != .plain)) {
            const q = code[i];
            var j = i + 1;
            while (j < code.len) : (j += 1) {
                if (code[j] == '\\' and j + 1 < code.len) {
                    j += 1;
                    continue;
                }
                if (code[j] == q) {
                    j += 1;
                    break;
                }
                if (q != '`' and code[j] == '\n' and fam != .json) break;
            }
            try span(&buf, gpa, "st", code[i..j]);
            i = j;
            continue;
        }
        if (std.ascii.isDigit(code[i]) and (i == 0 or !std.ascii.isAlphanumeric(code[i - 1]))) {
            var j = i + 1;
            while (j < code.len and (std.ascii.isDigit(code[j]) or code[j] == '.' or code[j] == '_')) j += 1;
            try span(&buf, gpa, "nu", code[i..j]);
            i = j;
            continue;
        }
        if (std.ascii.isAlphabetic(code[i]) or code[i] == '_') {
            var j = i + 1;
            while (j < code.len and (std.ascii.isAlphanumeric(code[j]) or code[j] == '_')) j += 1;
            const word = code[i..j];
            if (keyword(lang, word) or (fam == .sql and keyword("sql", word))) {
                try span(&buf, gpa, "kw", word);
            } else if (j < code.len and code[j] == '(') {
                try span(&buf, gpa, "fn", word);
            } else {
                try util.appendEscaped(&buf, gpa, word);
            }
            i = j;
            continue;
        }
        try util.appendEscaped(&buf, gpa, code[i .. i + 1]);
        i += 1;
    }
    return buf.toOwnedSlice(gpa);
}

fn span(buf: *std.ArrayList(u8), gpa: std.mem.Allocator, class: []const u8, text: []const u8) !void {
    try buf.appendSlice(gpa, "<span class=\"");
    try buf.appendSlice(gpa, class);
    try buf.appendSlice(gpa, "\">");
    try util.appendEscaped(buf, gpa, text);
    try buf.appendSlice(gpa, "</span>");
}

test "highlight zig keyword" {
    const gpa = std.testing.allocator;
    const html = try highlight(gpa, "const x = 1;", "zig");
    defer gpa.free(html);
    try std.testing.expect(std.mem.find(u8, html, "class=\"kw\"") != null);
    try std.testing.expect(std.mem.find(u8, html, "const") != null);
}
