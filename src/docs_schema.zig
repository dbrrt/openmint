//! Validation rules and documented defaults for docs.json.
//!
//! The rules are a data table, written from `references/docs-json.md` and the
//! published JSON Schema. A rule that fails produces a diagnostic with the key
//! path and the accepted values. Unknown keys are warnings (deviation DV-002).
//! Navigation containers are checked only at their top level; their contents
//! belong to the navigation spec (A02).
const std = @import("std");
const config = @import("config.zig");

const Allocator = std.mem.Allocator;
const Value = std.json.Value;

/// Where `writeJsonSchema` is published, for editors.
pub const schema_url = "https://dbrrt.github.io/openmint/docs.json";

const Kind = union(enum) {
    any,
    string,
    nonempty,
    min_len: usize,
    /// String length within inclusive bounds.
    len_range: [2]usize,
    prefix: []const u8,
    hex,
    boolean,
    number,
    int_range: [2]i64,
    choice: []const []const u8,
    /// `system` or `dark`, with a hint for the bare-theme-name mistake.
    codeblocks_mode,
    lang_code,
    /// Letters, digits, `_` and `-`.
    word_chars,
    /// Non-empty, no leading or trailing slash.
    folder,
    /// Non-empty, no leading slash.
    rel_dir,
    object: Obj,
    map: *const Kind,
    array: Arr,
    either: []const Kind,
};

const Field = struct { name: []const u8, kind: Kind, required: bool = false };

const Obj = struct {
    fields: []const Field,
    /// Unknown keys are tolerated without a warning (contents owned by a later spec).
    open: bool = false,
    exactly_one: []const []const u8 = &.{},
    forbidden: []const []const u8 = &.{},
    /// `{a, b}`: when key `a` is present, key `b` is required.
    needs: []const [2][]const u8 = &.{},
};

const Arr = struct {
    item: *const Kind,
    min: usize = 0,
    max: usize = std.math.maxInt(usize),
    /// Name of a string key whose value must differ between items.
    unique_key: []const u8 = "",
};

// Shared pieces ----------------------------------------------------------

const k_any: Kind = .any;
const k_string: Kind = .string;
const k_nonempty: Kind = .nonempty;
const k_bool: Kind = .boolean;
const k_hex: Kind = .hex;

const themes = [_][]const u8{ "mint", "maple", "palm", "willow", "linden", "almond", "aspen", "luma", "sequoia" };
const icon_styles = [_][]const u8{ "brands", "duotone", "light", "regular", "sharp-duotone-solid", "sharp-light", "sharp-regular", "sharp-solid", "sharp-thin", "solid", "thin" };
const icon_libraries = [_][]const u8{ "fontawesome", "lucide", "tabler" };
const shiki_themes = [_][]const u8{
    "andromeeda",                "aurora-x",          "ayu-dark",              "catppuccin-frappe",          "catppuccin-latte",
    "catppuccin-macchiato",      "catppuccin-mocha",  "dark-plus",             "dracula",                    "dracula-soft",
    "everforest-dark",           "everforest-light",  "github-dark",           "github-dark-default",        "github-dark-dimmed",
    "github-dark-high-contrast", "github-light",      "github-light-default",  "github-light-high-contrast", "gruvbox-dark-hard",
    "gruvbox-dark-medium",       "gruvbox-dark-soft", "gruvbox-light-hard",    "gruvbox-light-medium",       "gruvbox-light-soft",
    "houston",                   "kanagawa-dragon",   "kanagawa-lotus",        "kanagawa-wave",              "laserwave",
    "light-plus",                "material-theme",    "material-theme-darker", "material-theme-lighter",     "material-theme-ocean",
    "material-theme-palenight",  "min-dark",          "min-light",             "monokai",                    "night-owl",
    "nord",                      "one-dark-pro",      "one-light",             "plastic",                    "poimandres",
    "red",                       "rose-pine",         "rose-pine-dawn",        "rose-pine-moon",             "slack-dark",
    "slack-ochin",               "snazzy-light",      "solarized-dark",        "solarized-light",            "synthwave-84",
    "tokyo-night",               "vesper",            "vitesse-black",         "vitesse-dark",               "vitesse-light",
    "css-variables",
};
const thumbnail_presets = [_][]const u8{ "classic", "headline", "minimal", "ruled", "split", "sheet", "frame" };
const light_dark = [_][]const u8{ "light", "dark" };
const social_keys = [_][]const u8{ "x", "website", "facebook", "youtube", "discord", "slack", "github", "linkedin", "instagram", "hacker-news", "medium", "telegram", "twitter", "x-twitter", "earth-americas", "bluesky", "threads", "reddit", "podcast" };
const contextual_builtin = [_][]const u8{ "copy", "view", "assistant", "download-pdf", "download-spec", "chatgpt", "claude", "perplexity", "grok", "aistudio", "devin", "windsurf", "mcp", "add-mcp", "cursor", "vscode", "devin-mcp" };
const lang_codes = [_][]const u8{
    "am", "ar", "bg", "bho", "bn", "ca", "cn", "cs", "da", "de", "el", "en", "es", "et", "fi", "fil", "fr", "fr-CA", "ga", "gu", "ha", "he", "hi", "hr", "hu", "id", "is", "it", "ja", "ja-JP", "jp", "kn", "ko", "lb", "lt", "lv", "ml", "mr", "mt", "nb", "nl", "no", "pl", "pt", "pt-BR", "ro", "ru", "sk", "sl", "sr", "sv", "sw", "ta", "te", "th", "tr", "uk", "uz", "vi", "zh", "zh-CN", "zh-Hans", "zh-Hant", "zh-TW",
};

const icon_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "name", .kind = .nonempty, .required = true },
    .{ .name = "style", .kind = .{ .choice = &icon_styles } },
    .{ .name = "library", .kind = .{ .choice = &icon_libraries } },
} } };
const icon_variants = [_]Kind{ .string, icon_obj };
const k_icon: Kind = .{ .either = &icon_variants };

const color_pair: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "light", .kind = .hex },
    .{ .name = "dark", .kind = .hex },
} } };

const str_pair_required: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "light", .kind = .string, .required = true },
    .{ .name = "dark", .kind = .string, .required = true },
} } };

const logo_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "light", .kind = .string, .required = true },
    .{ .name = "dark", .kind = .string, .required = true },
    .{ .name = "href", .kind = .string },
} } };
const logo_variants = [_]Kind{ .{ .min_len = 3 }, logo_obj };
const logo_kind: Kind = .{ .either = &logo_variants };
const favicon_variants = [_]Kind{ .string, str_pair_required };
const favicon_kind: Kind = .{ .either = &favicon_variants };

const font_a: Kind = .{ .object = .{
    .fields = &.{
        .{ .name = "family", .kind = .string, .required = true },
        .{ .name = "weight", .kind = .number },
        .{ .name = "source", .kind = .nonempty },
        .{ .name = "format", .kind = .{ .choice = &.{ "woff", "woff2" } } },
    },
    .needs = &.{.{ "source", "format" }},
} };
const font_b: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "heading", .kind = font_a },
    .{ .name = "body", .kind = font_a },
} } };
const font_variants = [_]Kind{ font_a, font_b };
const fonts_kind: Kind = .{ .either = &font_variants };

const bg_image_variants = [_]Kind{ .string, str_pair_required };

const shiki_name: Kind = .{ .choice = &shiki_themes };
const shiki_pair: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "light", .kind = shiki_name, .required = true },
    .{ .name = "dark", .kind = shiki_name, .required = true },
} } };
const shiki_variants = [_]Kind{ shiki_name, shiki_pair };
const k_str: Kind = .string;
const codeblocks_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "theme", .kind = .{ .either = &shiki_variants } },
    .{ .name = "languages", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "custom", .kind = .{ .array = .{ .item = &k_str } } },
    } } } },
} } };
const codeblocks_variants = [_]Kind{ .codeblocks_mode, codeblocks_obj };

const thumb_override: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "preset", .kind = .{ .choice = &thumbnail_presets } },
    .{ .name = "appearance", .kind = .{ .choice = &light_dark } },
    .{ .name = "surface", .kind = .{ .choice = &.{ "neutral", "brand" } } },
    .{ .name = "background", .kind = .string },
    .{ .name = "eyebrow", .kind = .string },
} } };

// Navbar, footer, banner -------------------------------------------------

const nav_link_github: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .{ .choice = &.{"github"} }, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
    .{ .name = "label", .kind = .string },
    .{ .name = "icon", .kind = k_icon },
} } };
const nav_link_discord: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .{ .choice = &.{"discord"} }, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
    .{ .name = "label", .kind = .string },
    .{ .name = "icon", .kind = k_icon },
} } };
const nav_link_standard: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .string },
    .{ .name = "href", .kind = .string, .required = true },
    .{ .name = "label", .kind = .string, .required = true },
    .{ .name = "icon", .kind = k_icon },
} } };
const nav_link_variants = [_]Kind{ nav_link_standard, nav_link_github, nav_link_discord };
const nav_link_kind: Kind = .{ .either = &nav_link_variants };

const primary_button: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .{ .choice = &.{"button"} }, .required = true },
    .{ .name = "label", .kind = .string, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
} } };
const primary_github: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .{ .choice = &.{"github"} }, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
    .{ .name = "label", .kind = .string },
} } };
const primary_discord: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "type", .kind = .{ .choice = &.{"discord"} }, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
    .{ .name = "label", .kind = .string },
} } };
const primary_variants = [_]Kind{ primary_button, primary_github, primary_discord };

const navbar_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "links", .kind = .{ .array = .{ .item = &nav_link_kind } } },
    .{ .name = "primary", .kind = .{ .either = &primary_variants } },
} } };

const footer_link: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "label", .kind = .nonempty, .required = true },
    .{ .name = "href", .kind = .string, .required = true },
} } };
const footer_column: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "header", .kind = .nonempty },
    .{ .name = "items", .kind = .{ .array = .{ .item = &footer_link, .min = 1 } }, .required = true },
} } };
const social_value: Kind = .string;
const footer_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "socials", .kind = .{ .object = .{ .fields = &socials_fields } } },
    .{ .name = "links", .kind = .{ .array = .{ .item = &footer_column, .min = 1, .max = 4 } } },
} } };
const socials_fields = blk: {
    var out: [social_keys.len]Field = undefined;
    for (social_keys, 0..) |k, i| out[i] = .{ .name = k, .kind = social_value };
    break :blk out;
};

const banner_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "content", .kind = .nonempty, .required = true },
    .{ .name = "dismissible", .kind = .boolean },
    .{ .name = "type", .kind = .{ .choice = &.{ "info", "warning", "critical" } } },
    .{ .name = "color", .kind = color_pair },
} } };

// Contextual ---------------------------------------------------------------

const query_pair: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "key", .kind = .string, .required = true },
    .{ .name = "value", .kind = .string, .required = true },
} } };
const ctx_href_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "base", .kind = .string, .required = true },
    .{ .name = "query", .kind = .{ .array = .{ .item = &query_pair } } },
} } };
const ctx_href_variants = [_]Kind{ .string, ctx_href_obj };
const ctx_custom: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "title", .kind = .string, .required = true },
    .{ .name = "description", .kind = .string, .required = true },
    .{ .name = "icon", .kind = k_icon },
    .{ .name = "href", .kind = .{ .either = &ctx_href_variants }, .required = true },
} } };
const ctx_option_variants = [_]Kind{ .{ .choice = &contextual_builtin }, ctx_custom };
const ctx_option: Kind = .{ .either = &ctx_option_variants };

// Redirects, errors, variations, packages --------------------------------

const redirect_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "source", .kind = .string, .required = true },
    .{ .name = "destination", .kind = .string, .required = true },
    .{ .name = "permanent", .kind = .boolean },
} } };
const errors_404: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "redirect", .kind = .boolean },
    .{ .name = "title", .kind = .string },
    .{ .name = "description", .kind = .string },
} } };
const variation_option: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "id", .kind = .nonempty, .required = true },
    .{ .name = "label", .kind = .nonempty, .required = true },
} } };
const k_registry_map: Kind = .{ .map = &k_str };

// SEO ----------------------------------------------------------------------

const metatags_kind: Kind = .{ .map = &k_nonempty };
const seo_path: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "path", .kind = .folder, .required = true },
    .{ .name = "metatags", .kind = metatags_kind, .required = true },
} } };
const k_uri_list: Kind = .{ .array = .{ .item = &k_str } };
const seo_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "indexing", .kind = .{ .choice = &.{ "navigable", "all" } } },
    .{ .name = "metatags", .kind = metatags_kind },
    .{ .name = "paths", .kind = .{ .array = .{ .item = &seo_path, .unique_key = "path" } } },
    .{ .name = "organization", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "id", .kind = .string },
        .{ .name = "name", .kind = .nonempty },
        .{ .name = "legalName", .kind = .nonempty },
        .{ .name = "url", .kind = .string },
        .{ .name = "logo", .kind = .string },
        .{ .name = "sameAs", .kind = k_uri_list },
    } } } },
    .{ .name = "trailingSlash", .kind = .boolean },
} } };

// API ----------------------------------------------------------------------

const openapi_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "source", .kind = .nonempty, .required = true },
    .{ .name = "directory", .kind = .rel_dir },
    .{ .name = "slug", .kind = .{ .choice = &.{ "summary", "operationId" } } },
    .{ .name = "overlays", .kind = k_uri_list },
} } };
const openapi_item_variants = [_]Kind{ .nonempty, openapi_obj };
const openapi_item: Kind = .{ .either = &openapi_item_variants };
const openapi_variants = [_]Kind{ .nonempty, .{ .array = .{ .item = &openapi_item } }, openapi_obj };
const asyncapi_obj: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "source", .kind = .nonempty, .required = true },
    .{ .name = "directory", .kind = .rel_dir },
} } };
const asyncapi_variants = [_]Kind{ .nonempty, k_uri_list, asyncapi_obj };
const mdx_server_variants = [_]Kind{ .string, k_uri_list };

const api_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "openapi", .kind = .{ .either = &openapi_variants } },
    .{ .name = "asyncapi", .kind = .{ .either = &asyncapi_variants } },
    .{ .name = "playground", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "display", .kind = .{ .choice = &.{ "interactive", "simple", "none", "auth" } } },
        .{ .name = "proxy", .kind = .boolean },
        .{ .name = "credentials", .kind = .boolean },
    } } } },
    .{ .name = "params", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "expanded", .kind = .{ .choice = &.{ "all", "closed" } } },
        .{ .name = "post", .kind = k_uri_list },
    } } } },
    .{ .name = "optional", .kind = .{ .choice = &.{ "collapsed", "expanded", "static" } } },
    .{ .name = "url", .kind = .{ .choice = &.{"full"} } },
    .{ .name = "examples", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "languages", .kind = k_uri_list },
        .{ .name = "defaults", .kind = .{ .choice = &.{ "required", "all" } } },
        .{ .name = "prefill", .kind = .boolean },
        .{ .name = "autogenerate", .kind = .boolean },
    } } } },
    .{ .name = "mdx", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "auth", .kind = .{ .object = .{ .fields = &.{
            .{ .name = "method", .kind = .{ .choice = &.{ "bearer", "basic", "key", "cobo" } } },
            .{ .name = "name", .kind = .string },
        } } } },
        .{ .name = "server", .kind = .{ .either = &mdx_server_variants } },
    } } } },
} } };

// Integrations -------------------------------------------------------------

fn single(comptime key: []const u8, comptime kind: Kind) Kind {
    return .{ .object = .{ .fields = &.{.{ .name = key, .kind = kind, .required = true }} } };
}

const integrations_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "adobe", .kind = single("launchUrl", .string) },
    .{ .name = "amplitude", .kind = single("apiKey", .string) },
    .{ .name = "clarity", .kind = single("projectId", .string) },
    .{ .name = "fathom", .kind = single("siteId", .string) },
    .{ .name = "ga4", .kind = single("measurementId", .{ .prefix = "G" }) },
    .{ .name = "gtm", .kind = single("tagId", .{ .prefix = "G" }) },
    .{ .name = "heap", .kind = single("appId", .string) },
    .{ .name = "hightouch", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "writeKey", .kind = .string, .required = true },
        .{ .name = "apiHost", .kind = .string },
    } } } },
    .{ .name = "hotjar", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "hjid", .kind = .string, .required = true },
        .{ .name = "hjsv", .kind = .string, .required = true },
    } } } },
    .{ .name = "logrocket", .kind = single("appId", .string) },
    .{ .name = "mixpanel", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "projectToken", .kind = .string, .required = true },
        .{ .name = "region", .kind = .{ .choice = &.{ "us", "eu", "in" } } },
        .{ .name = "options", .kind = .{ .object = .{ .fields = &.{}, .open = true } } },
    } } } },
    .{ .name = "pirsch", .kind = single("id", .string) },
    .{ .name = "plausible", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "domain", .kind = .string, .required = true },
        .{ .name = "server", .kind = .string },
    } } } },
    .{ .name = "posthog", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "apiKey", .kind = .{ .prefix = "phc_" }, .required = true },
        .{ .name = "apiHost", .kind = .string },
        .{ .name = "sessionRecording", .kind = .boolean },
        .{ .name = "cookieless", .kind = .{ .choice = &.{ "always", "on_reject" } } },
    } } } },
    .{ .name = "segment", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "key", .kind = .string, .required = true },
        .{ .name = "cdnUrl", .kind = .string },
    } } } },
    .{ .name = "frontchat", .kind = single("snippetId", .{ .min_len = 6 }) },
    .{ .name = "intercom", .kind = single("appId", .{ .min_len = 6 }) },
    .{ .name = "clearbit", .kind = single("publicApiKey", .string) },
    .{ .name = "koala", .kind = single("publicApiKey", .{ .min_len = 2 }) },
    .{ .name = "onetrust", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "domainScript", .kind = .nonempty, .required = true },
        .{ .name = "categoryId", .kind = .nonempty },
        .{ .name = "scriptSource", .kind = .string },
    } } } },
    .{ .name = "transcend", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "bundleId", .kind = .word_chars, .required = true },
        .{ .name = "analyticsPurpose", .kind = .{ .len_range = .{ 1, 100 } } },
    } } } },
    .{ .name = "telemetry", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "enabled", .kind = .boolean },
    } } } },
    .{ .name = "cookies", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "key", .kind = .string },
        .{ .name = "value", .kind = .string },
    } } } },
} } };

// Navigation (top-level shape only) -------------------------------------

const k_any_list: Kind = .{ .array = .{ .item = &k_any } };
const lang_chrome = [_]Field{
    .{ .name = "banner", .kind = banner_kind },
    .{ .name = "footer", .kind = footer_kind },
    .{ .name = "navbar", .kind = navbar_kind },
};
const language_entry: Kind = .{ .object = .{ .open = true, .fields = &([_]Field{
    .{ .name = "language", .kind = .lang_code, .required = true },
    .{ .name = "default", .kind = .boolean },
    .{ .name = "hidden", .kind = .boolean },
} ++ lang_chrome) } };
const version_entry: Kind = .{ .object = .{ .open = true, .fields = &.{
    .{ .name = "version", .kind = .nonempty, .required = true },
    .{ .name = "default", .kind = .boolean },
    .{ .name = "tag", .kind = .string },
    .{ .name = "icon", .kind = k_icon },
    .{ .name = "basePath", .kind = .string },
} } };

fn globalEntry(comptime name_key: []const u8, comptime extra: []const Field) Kind {
    return .{ .object = .{ .fields = &([_]Field{
        .{ .name = name_key, .kind = .nonempty, .required = true },
        .{ .name = "hidden", .kind = .boolean },
        .{ .name = "href", .kind = .string, .required = true },
    } ++ extra[0..].*) } };
}
const icon_field = [_]Field{.{ .name = "icon", .kind = k_icon }};
const color_field = [_]Field{.{ .name = "color", .kind = color_pair }};
const global_tab = globalEntry("tab", &icon_field);
const global_anchor = globalEntry("anchor", &(icon_field ++ color_field));
const global_dropdown = globalEntry("dropdown", &(icon_field ++ color_field ++ [_]Field{.{ .name = "description", .kind = .string }}));
const global_language = globalEntry("language", &[_]Field{.{ .name = "default", .kind = .boolean }});
const global_version = globalEntry("version", &(icon_field ++ [_]Field{ .{ .name = "default", .kind = .boolean }, .{ .name = "tag", .kind = .string } }));
const global_product = globalEntry("product", &(icon_field ++ color_field ++ [_]Field{.{ .name = "description", .kind = .string }}));

const global_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "tabs", .kind = .{ .array = .{ .item = &global_tab } } },
    .{ .name = "anchors", .kind = .{ .array = .{ .item = &global_anchor } } },
    .{ .name = "dropdowns", .kind = .{ .array = .{ .item = &global_dropdown } } },
    .{ .name = "languages", .kind = .{ .array = .{ .item = &global_language } } },
    .{ .name = "versions", .kind = .{ .array = .{ .item = &global_version } } },
    .{ .name = "products", .kind = .{ .array = .{ .item = &global_product } } },
} } };

const navigation_kind: Kind = .{ .object = .{
    .fields = &.{
        .{ .name = "products", .kind = k_any_list },
        .{ .name = "languages", .kind = .{ .array = .{ .item = &language_entry } } },
        .{ .name = "versions", .kind = .{ .array = .{ .item = &version_entry } } },
        .{ .name = "tabs", .kind = k_any_list },
        .{ .name = "dropdowns", .kind = k_any_list },
        .{ .name = "anchors", .kind = k_any_list },
        .{ .name = "groups", .kind = k_any_list },
        .{ .name = "pages", .kind = k_any_list },
        .{ .name = "global", .kind = global_kind },
        .{ .name = "directory", .kind = .{ .choice = &.{ "none", "accordion", "card" } } },
    },
    .exactly_one = &.{ "products", "languages", "versions", "tabs", "dropdowns", "anchors", "groups", "pages" },
    .forbidden = &.{ "graphql", "mcp", "sdk" },
} };

// Root ---------------------------------------------------------------------

const root_kind: Kind = .{ .object = .{ .fields = &.{
    .{ .name = "$schema", .kind = .string },
    .{ .name = "theme", .kind = .{ .choice = &themes }, .required = true },
    .{ .name = "version", .kind = .{ .int_range = .{ 1, 2 } } },
    .{ .name = "themeVersion", .kind = .{ .int_range = .{ 1, 2 } } },
    .{ .name = "name", .kind = .nonempty, .required = true },
    .{ .name = "description", .kind = .string },
    .{ .name = "public", .kind = .boolean },
    .{ .name = "colors", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "primary", .kind = .hex, .required = true },
        .{ .name = "light", .kind = .hex },
        .{ .name = "dark", .kind = .hex },
    } } }, .required = true },
    .{ .name = "logo", .kind = logo_kind },
    .{ .name = "favicon", .kind = favicon_kind },
    .{ .name = "appearance", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "default", .kind = .{ .choice = &.{ "system", "light", "dark" } } },
        .{ .name = "strict", .kind = .boolean },
    } } } },
    .{ .name = "fonts", .kind = fonts_kind },
    .{ .name = "icons", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "library", .kind = .{ .choice = &icon_libraries }, .required = true },
    } } } },
    .{ .name = "background", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "decoration", .kind = .{ .choice = &.{ "gradient", "grid", "windows" } } },
        .{ .name = "color", .kind = color_pair },
        .{ .name = "image", .kind = .{ .either = &bg_image_variants } },
    } } } },
    .{ .name = "styling", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "eyebrows", .kind = .{ .choice = &.{ "section", "breadcrumbs" } } },
        .{ .name = "latex", .kind = .boolean },
        .{ .name = "codeblocks", .kind = .{ .either = &codeblocks_variants } },
    } } } },
    .{ .name = "thumbnails", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "preset", .kind = .{ .choice = &thumbnail_presets } },
        .{ .name = "appearance", .kind = .{ .choice = &light_dark } },
        .{ .name = "surface", .kind = .{ .choice = &.{ "brand", "neutral" } } },
        .{ .name = "background", .kind = .string },
        .{ .name = "fonts", .kind = .{ .object = .{
            .fields = &.{
                .{ .name = "family", .kind = .string, .required = true },
                .{ .name = "source", .kind = .string },
                .{ .name = "format", .kind = .{ .choice = &.{ "woff", "ttf", "otf" } } },
            },
            .needs = &.{.{ "source", "format" }},
        } } },
        .{ .name = "eyebrow", .kind = .{ .object = .{ .fields = &.{
            .{ .name = "source", .kind = .{ .choice = &.{ "group", "tab", "dropdown", "anchor", "language", "product", "version", "item", "none" } } },
            .{ .name = "style", .kind = .{ .choice = &.{ "plain", "bar", "pill" } } },
            .{ .name = "color", .kind = .hex },
        } } } },
    } } } },
    .{ .name = "navigation", .kind = navigation_kind, .required = true },
    .{ .name = "navbar", .kind = navbar_kind },
    .{ .name = "footer", .kind = footer_kind },
    .{ .name = "banner", .kind = banner_kind },
    .{ .name = "interaction", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "drilldown", .kind = .boolean },
    } } } },
    .{ .name = "contextual", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "options", .kind = .{ .array = .{ .item = &ctx_option } }, .required = true },
        .{ .name = "display", .kind = .{ .choice = &.{ "header", "toc" } } },
    } } } },
    .{ .name = "redirects", .kind = .{ .array = .{ .item = &redirect_kind } } },
    .{ .name = "errors", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "404", .kind = errors_404, .required = true },
    } } } },
    .{ .name = "variables", .kind = .{ .map = &k_str } },
    .{ .name = "variations", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "options", .kind = .{ .array = .{ .item = &variation_option, .min = 1 } }, .required = true },
    } } } },
    .{ .name = "packages", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "css", .kind = k_uri_list },
        .{ .name = "provider", .kind = .string },
        .{ .name = "registries", .kind = k_registry_map },
        .{ .name = "ssr", .kind = .boolean },
    } } } },
    .{ .name = "metadata", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "timestamp", .kind = .boolean },
    } } } },
    .{ .name = "markdown", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "schema", .kind = .boolean },
        .{ .name = "instructions", .kind = .{ .either = &.{ .string, k_uri_list } } },
    } } } },
    .{ .name = "seo", .kind = seo_kind },
    .{ .name = "search", .kind = .{ .object = .{ .fields = &.{
        .{ .name = "prompt", .kind = .string },
    } } } },
    .{ .name = "api", .kind = api_kind },
    .{ .name = "integrations", .kind = integrations_kind },
} } };

// Thumbnail overrides are validated where frontmatter and navigation items are read.
pub const thumbnail_override: Kind = thumb_override;
const mdx_server_kind: Kind = .{ .either = &mdx_server_variants };
comptime {
    _ = mdx_server_kind;
}

// Defaults -----------------------------------------------------------------

const Default = struct {
    path: []const u8,
    json: []const u8,
    /// Applies even when the parent object is absent. Otherwise only when the
    /// parent is present in the file.
    always: bool = true,
};

const defaults = [_]Default{
    .{ .path = "$schema", .json = "\"" ++ schema_url ++ "\"" },
    .{ .path = "version", .json = "1" },
    .{ .path = "themeVersion", .json = "1" },
    .{ .path = "appearance.default", .json = "\"system\"" },
    .{ .path = "appearance.strict", .json = "false" },
    .{ .path = "icons.library", .json = "\"fontawesome\"" },
    .{ .path = "styling.eyebrows", .json = "\"section\"" },
    .{ .path = "styling.codeblocks", .json = "\"system\"" },
    .{ .path = "thumbnails.surface", .json = "\"brand\"" },
    .{ .path = "thumbnails.eyebrow.source", .json = "\"group\"" },
    .{ .path = "banner.dismissible", .json = "false", .always = false },
    .{ .path = "banner.type", .json = "\"info\"", .always = false },
    .{ .path = "errors.404.redirect", .json = "true", .always = false },
    .{ .path = "metadata.timestamp", .json = "false" },
    .{ .path = "markdown.schema", .json = "true" },
    .{ .path = "seo.indexing", .json = "\"navigable\"" },
    .{ .path = "seo.trailingSlash", .json = "false" },
    .{ .path = "api.playground.display", .json = "\"interactive\"" },
    .{ .path = "api.playground.proxy", .json = "true" },
    .{ .path = "api.playground.credentials", .json = "false" },
    .{ .path = "api.params.expanded", .json = "\"closed\"" },
    .{ .path = "api.optional", .json = "\"collapsed\"" },
    .{ .path = "api.examples.defaults", .json = "\"all\"" },
    .{ .path = "api.examples.prefill", .json = "false" },
    .{ .path = "api.examples.autogenerate", .json = "true" },
    .{ .path = "packages.ssr", .json = "true", .always = false },
    .{ .path = "integrations.mixpanel.region", .json = "\"us\"", .always = false },
    .{ .path = "integrations.posthog.sessionRecording", .json = "true", .always = false },
    .{ .path = "integrations.segment.cdnUrl", .json = "\"https://cdn.segment.com\"", .always = false },
    .{ .path = "integrations.onetrust.categoryId", .json = "\"C0002\"", .always = false },
    .{ .path = "integrations.onetrust.scriptSource", .json = "\"https://cdn.cookielaw.org/scripttemplates/otSDKStub.js\"", .always = false },
    .{ .path = "integrations.transcend.analyticsPurpose", .json = "\"Analytics\"", .always = false },
};

/// The value at a dotted key path (`appearance.default`): what the file says,
/// else the documented default, else null. Array indices are not supported.
pub fn get(arena: Allocator, root: Value, path: []const u8) ?Value {
    if (lookup(root, path)) |v| return v;
    if (std.mem.eql(u8, path, "version")) {
        if (lookup(root, "themeVersion")) |v| return v;
    }
    if (std.mem.eql(u8, path, "contextual.display")) {
        const theme = lookupString(root, "theme") orelse "";
        const v = themeVersion(root);
        return .{ .string = if (std.mem.eql(u8, theme, "willow") and v == 2) "toc" else "header" };
    }
    if (std.mem.eql(u8, path, "thumbnails.preset")) {
        return if (themeVersion(root) == 2) Value{ .string = "ruled" } else null;
    }
    for (defaults) |d| {
        if (!std.mem.eql(u8, d.path, path)) continue;
        if (!d.always) {
            const dot = std.mem.lastIndexOfScalar(u8, path, '.') orelse return null;
            if (lookup(root, path[0..dot]) == null) return null;
        }
        return std.json.parseFromSliceLeaky(Value, arena, d.json, .{}) catch null;
    }
    return null;
}

fn themeVersion(root: Value) i64 {
    if (lookup(root, "version")) |v| if (v == .integer) return v.integer;
    if (lookup(root, "themeVersion")) |v| if (v == .integer) return v.integer;
    return 1;
}

fn lookupString(root: Value, path: []const u8) ?[]const u8 {
    const v = lookup(root, path) orelse return null;
    return if (v == .string) v.string else null;
}

fn lookup(root: Value, path: []const u8) ?Value {
    var cur = root;
    var it = std.mem.splitScalar(u8, path, '.');
    while (it.next()) |seg| {
        if (cur != .object) return null;
        cur = cur.object.get(seg) orelse return null;
    }
    return cur;
}

// Validation -------------------------------------------------------------

const Out = std.ArrayList(config.Diagnostic);

/// Checks a resolved docs.json value and appends diagnostics in document order.
pub fn validate(arena: Allocator, root: Value, diags: *Out) Allocator.Error!void {
    var v = Validator{ .arena = arena, .diags = diags };
    try v.check(root_kind, root, "");
}

const Validator = struct {
    arena: Allocator,
    diags: *Out,

    fn report(self: *Validator, severity: config.Severity, comptime fmt: []const u8, args: anytype) Allocator.Error!void {
        try self.diags.append(self.arena, .{
            .severity = severity,
            .message = try std.fmt.allocPrint(self.arena, fmt, args),
        });
    }

    fn childPath(self: *Validator, path: []const u8, key: []const u8) Allocator.Error![]const u8 {
        if (path.len == 0) return key;
        return std.fmt.allocPrint(self.arena, "{s}.{s}", .{ path, key });
    }

    fn shown(path: []const u8) []const u8 {
        return if (path.len == 0) "docs.json" else path;
    }

    fn mismatch(self: *Validator, kind: Kind, value: Value, path: []const u8) Allocator.Error!void {
        try self.report(.@"error", "{s}: expected {s}, found {s}", .{ shown(path), try self.describe(kind), typeName(value) });
    }

    fn check(self: *Validator, kind: Kind, value: Value, path: []const u8) Allocator.Error!void {
        switch (kind) {
            .any => {},
            .either => |variants| try self.checkEither(kind, variants, value, path),
            .object => |obj| {
                if (value != .object) return self.mismatch(kind, value, path);
                try self.checkObject(obj, value.object, path);
            },
            .map => |inner| {
                if (value != .object) return self.mismatch(kind, value, path);
                var it = value.object.iterator();
                while (it.next()) |entry| try self.check(inner.*, entry.value_ptr.*, try self.childPath(path, entry.key_ptr.*));
            },
            .array => |arr| {
                if (value != .array) return self.mismatch(kind, value, path);
                const items = value.array.items;
                if (items.len < arr.min) try self.report(.@"error", "{s}: has {d} items; at least {d} required", .{ shown(path), items.len, arr.min });
                if (items.len > arr.max) try self.report(.@"error", "{s}: has {d} items; at most {d} allowed", .{ shown(path), items.len, arr.max });
                for (items, 0..) |item, i| {
                    try self.check(arr.item.*, item, try std.fmt.allocPrint(self.arena, "{s}[{d}]", .{ path, i }));
                }
                if (arr.unique_key.len > 0) try self.checkUnique(arr.unique_key, items, path);
            },
            .boolean => if (value != .bool) try self.mismatch(kind, value, path),
            .number => if (value != .integer and value != .float) try self.mismatch(kind, value, path),
            .int_range => |r| {
                if (value != .integer) return self.mismatch(kind, value, path);
                if (value.integer < r[0] or value.integer > r[1]) {
                    try self.report(.@"error", "{s}: {d} is out of range; expected an integer from {d} to {d}", .{ shown(path), value.integer, r[0], r[1] });
                }
            },
            else => {
                if (value != .string) return self.mismatch(kind, value, path);
                try self.checkString(kind, value.string, path);
            },
        }
    }

    fn checkString(self: *Validator, kind: Kind, s: []const u8, path: []const u8) Allocator.Error!void {
        switch (kind) {
            .string => {},
            .nonempty => if (s.len == 0) try self.report(.@"error", "{s}: must not be empty", .{shown(path)}),
            .min_len => |n| if (s.len < n) try self.report(.@"error", "{s}: \"{s}\" is too short; at least {d} characters required", .{ shown(path), s, n }),
            .len_range => |r| if (s.len < r[0] or s.len > r[1]) try self.report(.@"error", "{s}: length {d} is not accepted; expected {d} to {d} characters", .{ shown(path), s.len, r[0], r[1] }),
            .prefix => |p| if (!std.mem.startsWith(u8, s, p)) try self.report(.@"error", "{s}: \"{s}\" must start with \"{s}\"", .{ shown(path), s, p }),
            .hex => if (!isHex(s)) try self.report(.@"error", "{s}: \"{s}\" is not a valid color; expected # followed by 3 or 6 hex digits, such as #0D9373", .{ shown(path), s }),
            .choice => |values| if (!contains(values, s)) try self.report(.@"error", "{s}: \"{s}\" is not accepted; expected one of: {s}", .{ shown(path), s, try join(self.arena, values) }),
            .codeblocks_mode => if (!contains(&.{ "system", "dark" }, s)) try self.report(.@"error", "{s}: \"{s}\" is not accepted; expected \"system\", \"dark\", or an object. To use a Shiki theme write {{\"theme\": \"{s}\"}}", .{ shown(path), s, s }),
            .lang_code => if (!isLanguageCode(s)) try self.report(.@"error", "{s}: \"{s}\" is not a supported language code; expected a code such as en, fr, zh-Hans, or a regional variant such as en-GB", .{ shown(path), s }),
            .word_chars => {
                var ok = s.len > 0;
                for (s) |c| {
                    if (!std.ascii.isAlphanumeric(c) and c != '_' and c != '-') ok = false;
                }
                if (!ok) try self.report(.@"error", "{s}: \"{s}\" is not accepted; expected letters, digits, _ and - only", .{ shown(path), s });
            },
            .folder => if (s.len == 0 or s[0] == '/' or s[s.len - 1] == '/') try self.report(.@"error", "{s}: \"{s}\" is not accepted; expected a folder relative to the docs root with no leading or trailing slash, such as guides/v2", .{ shown(path), s }),
            .rel_dir => if (s.len == 0 or s[0] == '/') try self.report(.@"error", "{s}: \"{s}\" is not accepted; expected a non-empty folder with no leading slash", .{ shown(path), s }),
            else => {},
        }
    }

    fn checkObject(self: *Validator, obj: Obj, map: std.json.ObjectMap, path: []const u8) Allocator.Error!void {
        var it = map.iterator();
        while (it.next()) |entry| {
            const key = entry.key_ptr.*;
            const child = try self.childPath(path, key);
            if (contains(obj.forbidden, key)) {
                try self.report(.@"error", "{s}: not accepted in this schema version", .{child});
                continue;
            }
            var found: ?Field = null;
            for (obj.fields) |field| if (std.mem.eql(u8, field.name, key)) {
                found = field;
                break;
            };
            if (found) |field| {
                try self.check(field.kind, entry.value_ptr.*, child);
            } else if (!obj.open and !contains(obj.exactly_one, key)) {
                try self.report(.warning, "{s}: unknown key; accepted keys: {s}", .{ child, try self.fieldNames(obj) });
            }
        }
        for (obj.fields) |field| {
            if (field.required and !map.contains(field.name)) {
                try self.report(.@"error", "{s}: required key is missing; expected {s}", .{ try self.childPath(path, field.name), try self.describe(field.kind) });
            }
        }
        if (obj.exactly_one.len > 0) {
            var present: std.ArrayList(u8) = .empty;
            var count: usize = 0;
            for (obj.exactly_one) |key| if (map.contains(key)) {
                if (count > 0) try present.appendSlice(self.arena, ", ");
                try present.appendSlice(self.arena, key);
                count += 1;
            };
            if (count != 1) {
                try self.report(.@"error", "{s}: exactly one of {s} is required; found {s}", .{
                    shown(path),
                    try join(self.arena, obj.exactly_one),
                    if (count == 0) "none" else present.items,
                });
            }
        }
        for (obj.needs) |pair| {
            if (map.contains(pair[0]) and !map.contains(pair[1])) {
                try self.report(.@"error", "{s}: required when {s} is set", .{ try self.childPath(path, pair[1]), pair[0] });
            }
        }
    }

    fn checkUnique(self: *Validator, key: []const u8, items: []Value, path: []const u8) Allocator.Error!void {
        for (items, 0..) |a, i| {
            const av = if (a == .object) a.object.get(key) orelse continue else continue;
            if (av != .string) continue;
            for (items[0..i]) |b| {
                const bv = if (b == .object) b.object.get(key) orelse continue else continue;
                if (bv == .string and std.mem.eql(u8, av.string, bv.string)) {
                    try self.report(.@"error", "{s}[{d}].{s}: \"{s}\" appears more than once", .{ path, i, key, av.string });
                    break;
                }
            }
        }
    }

    fn checkEither(self: *Validator, kind: Kind, variants: []const Kind, value: Value, path: []const u8) Allocator.Error!void {
        var best: ?[]config.Diagnostic = null;
        var best_score: usize = std.math.maxInt(usize);
        for (variants) |variant| {
            if (!typeMatches(variant, value)) continue;
            var scratch: Out = .empty;
            var inner = Validator{ .arena = self.arena, .diags = &scratch };
            try inner.check(variant, value, path);
            const score: usize = scratch.items.len;
            if (score < best_score) {
                best_score = score;
                best = scratch.items;
            }
            if (score == 0) break;
        }
        if (best) |items| {
            for (items) |d| try self.diags.append(self.arena, d);
        } else try self.mismatch(kind, value, path);
    }

    fn fieldNames(self: *Validator, obj: Obj) Allocator.Error![]const u8 {
        var out: std.ArrayList(u8) = .empty;
        for (obj.fields, 0..) |f, i| {
            if (i > 0) try out.appendSlice(self.arena, ", ");
            try out.appendSlice(self.arena, f.name);
        }
        for (obj.exactly_one) |name| {
            if (out.items.len > 0) try out.appendSlice(self.arena, ", ");
            try out.appendSlice(self.arena, name);
        }
        return out.items;
    }

    fn describe(self: *Validator, kind: Kind) Allocator.Error![]const u8 {
        return switch (kind) {
            .any => "any value",
            .string => "a string",
            .nonempty => "a non-empty string",
            .min_len => |n| try std.fmt.allocPrint(self.arena, "a string of at least {d} characters", .{n}),
            .len_range => |r| try std.fmt.allocPrint(self.arena, "a string of {d} to {d} characters", .{ r[0], r[1] }),
            .prefix => |p| try std.fmt.allocPrint(self.arena, "a string starting with \"{s}\"", .{p}),
            .hex => "a color: # followed by 3 or 6 hex digits",
            .boolean => "true or false",
            .number => "a number",
            .int_range => |r| try std.fmt.allocPrint(self.arena, "an integer from {d} to {d}", .{ r[0], r[1] }),
            .choice => |values| try std.fmt.allocPrint(self.arena, "one of: {s}", .{try join(self.arena, values)}),
            .codeblocks_mode => "\"system\", \"dark\", or an object",
            .lang_code => "a language code such as en or pt-BR",
            .word_chars => "letters, digits, _ and -",
            .folder => "a folder with no leading or trailing slash",
            .rel_dir => "a folder with no leading slash",
            .object => |obj| try std.fmt.allocPrint(self.arena, "an object with keys: {s}", .{try self.fieldNames(obj)}),
            .map => "an object of values",
            .array => |a| try std.fmt.allocPrint(self.arena, "an array of {s}", .{try self.describe(a.item.*)}),
            .either => |variants| blk: {
                var out: std.ArrayList(u8) = .empty;
                for (variants, 0..) |v, i| {
                    if (i > 0) try out.appendSlice(self.arena, " or ");
                    try out.appendSlice(self.arena, try self.describe(v));
                }
                break :blk out.items;
            },
        };
    }
};

fn typeMatches(kind: Kind, value: Value) bool {
    return switch (kind) {
        .any => true,
        .boolean => value == .bool,
        .number => value == .integer or value == .float,
        .int_range => value == .integer,
        .object, .map => value == .object,
        .array => value == .array,
        .either => |vs| {
            for (vs) |v| if (typeMatches(v, value)) return true;
            return false;
        },
        else => value == .string,
    };
}

fn typeName(v: Value) []const u8 {
    return switch (v) {
        .null => "null",
        .bool => "a boolean",
        .integer, .float, .number_string => "a number",
        .string => "a string",
        .array => "an array",
        .object => "an object",
    };
}

fn contains(values: []const []const u8, s: []const u8) bool {
    for (values) |v| if (std.mem.eql(u8, v, s)) return true;
    return false;
}

fn join(arena: Allocator, values: []const []const u8) Allocator.Error![]const u8 {
    return std.mem.join(arena, ", ", values);
}

fn isHex(s: []const u8) bool {
    if (s.len != 4 and s.len != 7) return false;
    if (s[0] != '#') return false;
    for (s[1..]) |c| if (!std.ascii.isHex(c)) return false;
    return true;
}

fn isLanguageCode(s: []const u8) bool {
    if (contains(&lang_codes, s)) return true;
    if (std.mem.eql(u8, s, "es-419")) return true;
    // Base code plus a two-letter region, never for cn/jp.
    const dash = std.mem.indexOfScalar(u8, s, '-') orelse return false;
    const base = s[0..dash];
    const region = s[dash + 1 ..];
    if (std.mem.eql(u8, base, "cn") or std.mem.eql(u8, base, "jp")) return false;
    if (region.len != 2 or !std.ascii.isUpper(region[0]) or !std.ascii.isUpper(region[1])) return false;
    return contains(&lang_codes, base);
}

// JSON Schema ------------------------------------------------------------

/// Writes the rules as a JSON Schema, which gives editors completion and checks.
/// Two rules cannot be said in one: keys that must differ between items, and
/// that unknown keys are only warnings.
pub fn writeJsonSchema(arena: Allocator, writer: *std.Io.Writer) !void {
    var js: std.json.Stringify = .{ .writer = writer, .options = .{ .whitespace = .indent_2 } };
    try js.beginObject();
    try js.objectField("$schema");
    try js.write("http://json-schema.org/draft-07/schema#");
    try js.objectField("$id");
    try js.write(schema_url);
    try js.objectField("title");
    try js.write("OpenMint docs.json");
    try writeRules(&js, arena, root_kind, "");
    try js.endObject();
    try writer.writeByte('\n');
}

fn writeSchema(js: *std.json.Stringify, arena: Allocator, kind: Kind, path: []const u8) anyerror!void {
    try js.beginObject();
    try writeRules(js, arena, kind, path);
    for (defaults) |d| if (std.mem.eql(u8, d.path, path)) {
        try js.objectField("default");
        try js.write(try std.json.parseFromSliceLeaky(Value, arena, d.json, .{}));
    };
    try js.endObject();
}

/// Writes the keywords for a rule into the object that `js` is in.
fn writeRules(js: *std.json.Stringify, arena: Allocator, kind: Kind, path: []const u8) anyerror!void {
    const type_name: ?[]const u8 = switch (kind) {
        .any, .either => null,
        .object, .map => "object",
        .array => "array",
        .boolean => "boolean",
        .number => "number",
        .int_range => "integer",
        else => "string",
    };
    if (type_name) |name| {
        try js.objectField("type");
        try js.write(name);
    }
    switch (kind) {
        .any, .string, .boolean, .number => {},
        .nonempty => try keyword(js, "minLength", 1),
        .min_len => |n| try keyword(js, "minLength", n),
        .len_range => |r| {
            try keyword(js, "minLength", r[0]);
            try keyword(js, "maxLength", r[1]);
        },
        .prefix => |p| try keyword(js, "pattern", try std.fmt.allocPrint(arena, "^{s}", .{p})),
        .hex => try keyword(js, "pattern", "^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$"),
        .int_range => |r| {
            try keyword(js, "minimum", r[0]);
            try keyword(js, "maximum", r[1]);
        },
        .choice => |values| try keyword(js, "enum", values),
        .codeblocks_mode => try keyword(js, "enum", [_][]const u8{ "system", "dark" }),
        .lang_code => {
            // The list is for completion. The pattern adds regional variants.
            var bases: std.ArrayList([]const u8) = .empty;
            for (lang_codes) |code| if (!contains(&.{ "cn", "jp" }, code)) try bases.append(arena, code);
            try js.objectField("anyOf");
            try js.beginArray();
            try js.write(.{ .@"enum" = &lang_codes });
            try js.write(.{ .pattern = try std.fmt.allocPrint(arena, "^(es-419|({s})-[A-Z]{{2}})$", .{try std.mem.join(arena, "|", bases.items)}) });
            try js.endArray();
        },
        .word_chars => try keyword(js, "pattern", "^[A-Za-z0-9_-]+$"),
        .folder => try keyword(js, "pattern", "^[^/](.*[^/])?$"),
        .rel_dir => try keyword(js, "pattern", "^[^/]"),
        .map => |inner| {
            try js.objectField("additionalProperties");
            try writeSchema(js, arena, inner.*, "?");
        },
        .array => |arr| {
            try js.objectField("items");
            try writeSchema(js, arena, arr.item.*, "?");
            if (arr.min > 0) try keyword(js, "minItems", arr.min);
            if (arr.max < std.math.maxInt(usize)) try keyword(js, "maxItems", arr.max);
        },
        .either => |variants| {
            try js.objectField("anyOf");
            try js.beginArray();
            for (variants) |variant| {
                try js.beginObject();
                try writeRules(js, arena, variant, path);
                try js.endObject();
            }
            try js.endArray();
        },
        .object => |obj| try writeObject(js, arena, obj, path),
    }
}

fn writeObject(js: *std.json.Stringify, arena: Allocator, obj: Obj, path: []const u8) anyerror!void {
    try js.objectField("properties");
    try js.beginObject();
    for (obj.fields) |field| {
        try js.objectField(field.name);
        try writeSchema(js, arena, field.kind, if (path.len == 0) field.name else try std.fmt.allocPrint(arena, "{s}.{s}", .{ path, field.name }));
    }
    try js.endObject();
    var required: std.ArrayList([]const u8) = .empty;
    for (obj.fields) |field| if (field.required) try required.append(arena, field.name);
    if (required.items.len > 0) try keyword(js, "required", required.items);
    if (!obj.open) try keyword(js, "additionalProperties", false);
    if (obj.exactly_one.len > 0) {
        try js.objectField("oneOf");
        try js.beginArray();
        for (obj.exactly_one) |key| try js.write(.{ .required = [_][]const u8{key} });
        try js.endArray();
    }
    if (obj.needs.len > 0) {
        try js.objectField("dependencies");
        try js.beginObject();
        for (obj.needs) |pair| {
            try js.objectField(pair[0]);
            try js.write([_][]const u8{pair[1]});
        }
        try js.endObject();
    }
}

fn keyword(js: *std.json.Stringify, name: []const u8, value: anytype) !void {
    try js.objectField(name);
    try js.write(value);
}

// Tests ----------------------------------------------------------------

test "the JSON Schema has the rules" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var out: std.Io.Writer.Allocating = .init(arena);
    try writeJsonSchema(arena, &out.writer);
    const root = try std.json.parseFromSliceLeaky(Value, arena, out.written(), .{});
    try std.testing.expectEqual(root_kind.object.fields.len, lookup(root, "properties").?.object.count());
    try std.testing.expectEqual(themes.len, lookup(root, "properties.theme.enum").?.array.items.len);
    try std.testing.expectEqual(4, lookup(root, "required").?.array.items.len);
    try std.testing.expectEqual(8, lookup(root, "properties.navigation.oneOf").?.array.items.len);
    try std.testing.expectEqualStrings("system", lookupString(root, "properties.appearance.properties.default.default").?);
    try std.testing.expectEqualStrings(schema_url, lookupString(root, "properties.$schema.default").?);
}

const min_valid =
    \\{"theme":"mint","name":"Acme","colors":{"primary":"#0D9373"},"navigation":{"pages":["index"]}}
;

fn run(arena: Allocator, text: []const u8) !Out {
    const root = try std.json.parseFromSliceLeaky(Value, arena, text, .{});
    var out: Out = .empty;
    try validate(arena, root, &out);
    return out;
}

/// Asserts that exactly the given diagnostic fragments appear, in order.
fn expectDiags(text: []const u8, expected: []const []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const out = try run(arena_state.allocator(), text);
    if (out.items.len != expected.len) {
        for (out.items) |d| std.debug.print("  got: {s}\n", .{d.message});
        return error.WrongDiagnosticCount;
    }
    for (out.items, expected) |d, frag| {
        if (std.mem.indexOf(u8, d.message, frag) == null) {
            std.debug.print("  got: {s}\n  want fragment: {s}\n", .{ d.message, frag });
            return error.WrongDiagnostic;
        }
    }
}

fn withKey(arena: Allocator, extra: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{{\"theme\":\"mint\",\"name\":\"A\",\"colors\":{{\"primary\":\"#fff\"}},\"navigation\":{{\"pages\":[\"i\"]}},{s}}}", .{extra});
}

fn expectKey(extra: []const u8, expected: []const []const u8) !void {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    try expectDiags(try withKey(arena_state.allocator(), extra), expected);
}

test "minimum config has no diagnostics" {
    try expectDiags(min_valid, &.{});
}

test "required root keys are reported with their path" {
    try expectDiags("{}", &.{ "theme: required key is missing", "name: required key is missing", "colors: required key is missing", "navigation: required key is missing" });
    try expectDiags("{\"theme\":\"mint\",\"name\":\"\",\"colors\":{},\"navigation\":{\"pages\":[]}}", &.{ "name: must not be empty", "colors.primary: required key is missing" });
}

test "enum errors list the accepted values" {
    try expectKey("\"appearance\":{\"default\":\"auto\"}", &.{"appearance.default: \"auto\" is not accepted; expected one of: system, light, dark"});
    try expectDiags("{\"theme\":\"fancy\",\"name\":\"A\",\"colors\":{\"primary\":\"#fff\"},\"navigation\":{\"pages\":[]}}", &.{"theme: \"fancy\" is not accepted; expected one of: mint, maple"});
}

test "colors accept 3 or 6 digits only" {
    try expectKey("\"background\":{\"color\":{\"light\":\"#12345678\",\"dark\":\"#abc\"}}", &.{"background.color.light: \"#12345678\" is not a valid color"});
}

test "version range and alias" {
    try expectKey("\"version\":3", &.{"version: 3 is out of range; expected an integer from 1 to 2"});
    try expectKey("\"themeVersion\":2,\"version\":1", &.{});
}

test "unknown keys warn with accepted keys" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const out = try run(arena_state.allocator(), try withKey(arena_state.allocator(), "\"colour\":1,\"appearance\":{\"mode\":1}"));
    try std.testing.expectEqual(@as(usize, 2), out.items.len);
    try std.testing.expectEqual(config.Severity.warning, out.items[0].severity);
    try std.testing.expect(std.mem.indexOf(u8, out.items[0].message, "colour: unknown key; accepted keys:") != null);
    try std.testing.expect(std.mem.indexOf(u8, out.items[1].message, "appearance.mode: unknown key") != null);
}

test "logo, favicon and background image accept both forms" {
    try expectKey("\"logo\":\"/l.svg\",\"favicon\":{\"light\":\"/a\",\"dark\":\"/b\"},\"background\":{\"image\":\"/x.png\"}", &.{});
    try expectKey("\"logo\":{\"light\":\"/a\"}", &.{"logo.dark: required key is missing"});
    try expectKey("\"logo\":\"ab\"", &.{"too short"});
    try expectKey("\"background\":{\"image\":{\"light\":\"/a\"}}", &.{"background.image.dark: required key is missing"});
}

test "fonts forms and source/format dependency" {
    try expectKey("\"fonts\":{\"family\":\"Inter\",\"weight\":550}", &.{});
    try expectKey("\"fonts\":{\"heading\":{\"family\":\"Sora\"},\"body\":{\"family\":\"Inter\"}}", &.{});
    try expectKey("\"fonts\":{\"family\":\"X\",\"source\":\"/f.woff2\"}", &.{"fonts.format: required when source is set"});
    try expectKey("\"fonts\":{\"family\":\"X\",\"source\":\"/f\",\"format\":\"ttf\"}", &.{"fonts.format: \"ttf\" is not accepted; expected one of: woff, woff2"});
}

test "icons library is required inside icons" {
    try expectKey("\"icons\":{}", &.{"icons.library: required key is missing"});
    try expectKey("\"icons\":{\"library\":\"lucide\"}", &.{});
}

test "codeblocks forms" {
    try expectKey("\"styling\":{\"codeblocks\":\"dark\",\"latex\":true,\"eyebrows\":\"breadcrumbs\"}", &.{});
    try expectKey("\"styling\":{\"codeblocks\":\"dracula\"}", &.{"styling.codeblocks: \"dracula\" is not accepted; expected \"system\", \"dark\", or an object. To use a Shiki theme write {\"theme\": \"dracula\"}"});
    try expectKey("\"styling\":{\"codeblocks\":{\"theme\":{\"light\":\"github-light\",\"dark\":\"github-dark\"},\"languages\":{\"custom\":[\"g.json\"]}}}", &.{});
    try expectKey("\"styling\":{\"codeblocks\":{\"theme\":{\"light\":\"github-light\"}}}", &.{"styling.codeblocks.theme.dark: required key is missing"});
    try expectKey("\"styling\":{\"codeblocks\":{\"theme\":\"nope\"}}", &.{"styling.codeblocks.theme: \"nope\" is not accepted"});
}

test "thumbnails" {
    try expectKey("\"thumbnails\":{\"preset\":\"split\",\"eyebrow\":{\"source\":\"tab\",\"style\":\"pill\",\"color\":\"#fff\"},\"fonts\":{\"family\":\"X\",\"source\":\"/f\",\"format\":\"otf\"}}", &.{});
    try expectKey("\"thumbnails\":{\"fonts\":{\"family\":\"X\",\"source\":\"/f\",\"format\":\"woff2\"}}", &.{"thumbnails.fonts.format: \"woff2\" is not accepted"});
    try expectKey("\"thumbnails\":{\"preset\":\"wide\"}", &.{"thumbnails.preset: \"wide\" is not accepted"});
}

test "icon value type" {
    try expectKey("\"navbar\":{\"links\":[{\"label\":\"B\",\"href\":\"/b\",\"icon\":{\"name\":\"book\",\"style\":\"solid\",\"library\":\"lucide\"}}]}", &.{});
    try expectKey("\"navbar\":{\"links\":[{\"label\":\"B\",\"href\":\"/b\",\"icon\":{\"style\":\"bold\"}}]}", &.{ "navbar.links[0].icon.style: \"bold\" is not accepted", "navbar.links[0].icon.name: required key is missing" });
}

test "navigation root needs exactly one container and rejects graphql, mcp, sdk" {
    try expectDiags("{\"theme\":\"mint\",\"name\":\"A\",\"colors\":{\"primary\":\"#fff\"},\"navigation\":{}}", &.{"navigation: exactly one of products, languages, versions, tabs, dropdowns, anchors, groups, pages is required; found none"});
    try expectDiags("{\"theme\":\"mint\",\"name\":\"A\",\"colors\":{\"primary\":\"#fff\"},\"navigation\":{\"pages\":[],\"tabs\":[]}}", &.{"found tabs, pages"});
    try expectDiags("{\"theme\":\"mint\",\"name\":\"A\",\"colors\":{\"primary\":\"#fff\"},\"navigation\":{\"pages\":[],\"sdk\":{}}}", &.{"navigation.sdk: not accepted in this schema version"});
}

test "navigation global, directory, versions, languages" {
    const base = "{\"theme\":\"mint\",\"name\":\"A\",\"colors\":{\"primary\":\"#fff\"},\"navigation\":";
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    try expectDiags(try std.fmt.allocPrint(a, "{s}{{\"pages\":[],\"directory\":\"card\",\"global\":{{\"anchors\":[{{\"anchor\":\"S\",\"href\":\"https://s\",\"color\":{{\"light\":\"#fff\"}}}}]}}}}}}", .{base}), &.{});
    try expectDiags(try std.fmt.allocPrint(a, "{s}{{\"pages\":[],\"directory\":\"grid\",\"global\":{{\"tabs\":[{{\"tab\":\"T\"}}]}}}}}}", .{base}), &.{ "navigation.directory: \"grid\" is not accepted; expected one of: none, accordion, card", "navigation.global.tabs[0].href: required key is missing" });
    try expectDiags(try std.fmt.allocPrint(a, "{s}{{\"versions\":[{{\"version\":\"v1\",\"default\":true,\"tag\":\"Latest\",\"basePath\":\"v1\",\"groups\":[]}}]}}}}", .{base}), &.{});
    try expectDiags(try std.fmt.allocPrint(a, "{s}{{\"languages\":[{{\"language\":\"en-GB\",\"default\":true,\"banner\":{{\"content\":\"hi\"}},\"groups\":[]}},{{\"language\":\"xx\"}},{{\"language\":\"cn-CN\"}},{{\"language\":\"es-419\"}}]}}}}", .{base}), &.{ "navigation.languages[1].language: \"xx\" is not a supported language code", "navigation.languages[2].language: \"cn-CN\" is not a supported" });
    try expectDiags(try std.fmt.allocPrint(a, "{s}{{\"languages\":[{{\"language\":\"en\",\"banner\":{{}}}}]}}}}", .{base}), &.{"navigation.languages[0].banner.content: required key is missing"});
}

test "navbar links and primary variants" {
    try expectKey("\"navbar\":{\"links\":[{\"type\":\"github\",\"href\":\"https://github.com/a/b\"},{\"type\":\"discord\",\"href\":\"https://d\"},{\"label\":\"Blog\",\"href\":\"/blog\"}],\"primary\":{\"type\":\"button\",\"label\":\"Go\",\"href\":\"/go\"}}", &.{});
    try expectKey("\"navbar\":{\"links\":[{\"type\":\"github\"}]}", &.{"navbar.links[0].href: required key is missing"});
    try expectKey("\"navbar\":{\"links\":[{\"href\":\"/x\"}]}", &.{"navbar.links[0].label: required key is missing"});
    try expectKey("\"navbar\":{\"primary\":{\"type\":\"button\",\"href\":\"/go\"}}", &.{"navbar.primary.label: required key is missing"});
}

test "footer socials and link columns" {
    try expectKey("\"footer\":{\"socials\":{\"x\":\"https://x.com/a\",\"github\":\"https://g\"},\"links\":[{\"header\":\"Co\",\"items\":[{\"label\":\"About\",\"href\":\"/a\"}]}]}", &.{});
    try expectKey("\"footer\":{\"socials\":{\"myspace\":\"https://m\"}}", &.{"footer.socials.myspace: unknown key; accepted keys: x, website"});
    try expectKey("\"footer\":{\"links\":[{\"items\":[{\"label\":\"a\",\"href\":\"/\"}]},{\"items\":[{\"label\":\"a\",\"href\":\"/\"}]},{\"items\":[{\"label\":\"a\",\"href\":\"/\"}]},{\"items\":[{\"label\":\"a\",\"href\":\"/\"}]},{\"items\":[{\"label\":\"a\",\"href\":\"/\"}]}]}", &.{"footer.links: has 5 items; at most 4 allowed"});
    try expectKey("\"footer\":{\"links\":[{\"items\":[]}]}", &.{"footer.links[0].items: has 0 items; at least 1 required"});
}

test "banner" {
    try expectKey("\"banner\":{\"content\":\"hi\",\"type\":\"critical\",\"dismissible\":true,\"color\":{\"light\":\"#000\",\"dark\":\"#111\"}}", &.{});
    try expectKey("\"banner\":{\"type\":\"info\"}", &.{"banner.content: required key is missing"});
    try expectKey("\"banner\":{\"content\":\"x\",\"color\":\"#fff\"}", &.{"banner.color: expected an object"});
    try expectKey("\"banner\":{\"content\":\"x\",\"type\":\"error\"}", &.{"banner.type: \"error\" is not accepted; expected one of: info, warning, critical"});
}

test "contextual" {
    try expectKey("\"contextual\":{\"options\":[\"copy\",{\"title\":\"T\",\"description\":\"D\",\"href\":{\"base\":\"https://x\",\"query\":[{\"key\":\"q\",\"value\":\"$page\"}]}}],\"display\":\"toc\"}", &.{});
    try expectKey("\"contextual\":{}", &.{"contextual.options: required key is missing"});
    try expectKey("\"contextual\":{\"options\":[\"paste\"]}", &.{"contextual.options[0]"});
    try expectKey("\"contextual\":{\"options\":[{\"title\":\"T\"}]}", &.{ "contextual.options[0].description: required key is missing", "contextual.options[0].href: required key is missing" });
}

test "redirects errors variables variations packages" {
    try expectKey("\"redirects\":[{\"source\":\"/a\",\"destination\":\"/b\",\"permanent\":false}]", &.{});
    try expectKey("\"redirects\":[{\"source\":\"/a\"}]", &.{"redirects[0].destination: required key is missing"});
    try expectKey("\"errors\":{}", &.{"errors.404: required key is missing"});
    try expectKey("\"errors\":{\"404\":{\"redirect\":false,\"title\":\"NF\",\"description\":\"x\"}}", &.{});
    try expectKey("\"variables\":{\"app-name\":\"A\",\"n\":1}", &.{"variables.n: expected a string, found a number"});
    try expectKey("\"variations\":{\"options\":[]}", &.{"variations.options: has 0 items; at least 1 required"});
    try expectKey("\"variations\":{\"options\":[{\"id\":\"a\",\"label\":\"A\"}]}", &.{});
    try expectKey("\"packages\":{\"css\":[\"@a/ui/x.css\"],\"provider\":\"/p.jsx\",\"registries\":{\"@a\":\"https://r\"},\"ssr\":false}", &.{});
}

test "metadata markdown seo search" {
    try expectKey("\"metadata\":{\"timestamp\":true},\"markdown\":{\"schema\":false,\"instructions\":[\"a\",\"b\"]},\"search\":{\"prompt\":\"Find\"}", &.{});
    try expectKey("\"markdown\":{\"instructions\":\"one\"}", &.{});
    try expectKey("\"seo\":{\"indexing\":\"all\",\"trailingSlash\":true,\"metatags\":{\"og:site_name\":\"A\"},\"paths\":[{\"path\":\"guides/v2\",\"metatags\":{\"a\":\"b\"}}],\"organization\":{\"name\":\"A\",\"sameAs\":[\"https://x\"]}}", &.{});
    try expectKey("\"seo\":{\"indexing\":\"some\"}", &.{"seo.indexing: \"some\" is not accepted; expected one of: navigable, all"});
    try expectKey("\"seo\":{\"metatags\":{\"a\":\"\"}}", &.{"seo.metatags.a: must not be empty"});
    try expectKey("\"seo\":{\"paths\":[{\"path\":\"/g\",\"metatags\":{}},{\"path\":\"x\",\"metatags\":{}},{\"path\":\"x\",\"metatags\":{}}]}", &.{ "seo.paths[0].path: \"/g\" is not accepted", "seo.paths[2].path: \"x\" appears more than once" });
}

test "api" {
    try expectKey("\"api\":{\"openapi\":\"o.yaml\",\"asyncapi\":[\"a.yaml\"],\"playground\":{\"display\":\"auth\",\"proxy\":false,\"credentials\":true},\"params\":{\"expanded\":\"all\",\"post\":[\"nullable\"]},\"optional\":\"static\",\"url\":\"full\",\"examples\":{\"languages\":[\"curl\"],\"defaults\":\"required\",\"prefill\":true,\"autogenerate\":false},\"mdx\":{\"auth\":{\"method\":\"bearer\",\"name\":\"Authorization\"},\"server\":[\"https://a\"]}}", &.{});
    try expectKey("\"api\":{\"openapi\":[\"a.yaml\",{\"source\":\"b.yaml\",\"directory\":\"specs\",\"slug\":\"operationId\",\"overlays\":[]}]}", &.{});
    try expectKey("\"api\":{\"openapi\":{\"source\":\"b.yaml\",\"directory\":\"/specs\"}}", &.{"api.openapi.directory: \"/specs\" is not accepted"});
    try expectKey("\"api\":{\"playground\":{\"display\":\"hidden\"}}", &.{"api.playground.display: \"hidden\" is not accepted; expected one of: interactive, simple, none, auth"});
    try expectKey("\"api\":{\"mdx\":{\"auth\":{\"method\":\"oauth\"}}}", &.{"api.mdx.auth.method: \"oauth\" is not accepted; expected one of: bearer, basic, key, cobo"});
    try expectKey("\"api\":{\"url\":\"short\"}", &.{"api.url"});
}

test "integrations" {
    try expectKey("\"integrations\":{\"ga4\":{\"measurementId\":\"G-1\"},\"posthog\":{\"apiKey\":\"phc_1\",\"cookieless\":\"always\"},\"mixpanel\":{\"projectToken\":\"t\",\"region\":\"eu\",\"options\":{\"x\":1}},\"onetrust\":{\"domainScript\":\"d\"},\"transcend\":{\"bundleId\":\"a_b-1\"},\"telemetry\":{\"enabled\":false},\"cookies\":{\"key\":\"k\",\"value\":\"v\"},\"intercom\":{\"appId\":\"abcdef\"},\"koala\":{\"publicApiKey\":\"ab\"}}", &.{});
    try expectKey("\"integrations\":{\"ga4\":{\"measurementId\":\"X1\"},\"posthog\":{\"apiKey\":\"abc\"},\"intercom\":{\"appId\":\"abc\"}}", &.{ "integrations.ga4.measurementId: \"X1\" must start with \"G\"", "integrations.posthog.apiKey: \"abc\" must start with \"phc_\"", "integrations.intercom.appId: \"abc\" is too short" });
    try expectKey("\"integrations\":{\"hotjar\":{\"hjid\":\"1\"},\"transcend\":{\"bundleId\":\"a b\"},\"mixpanel\":{\"projectToken\":\"t\",\"region\":\"jp\"}}", &.{ "integrations.hotjar.hjsv: required key is missing", "integrations.transcend.bundleId", "integrations.mixpanel.region: \"jp\" is not accepted; expected one of: us, eu, in" });
    try expectKey("\"integrations\":{\"fancytrack\":{}}", &.{"integrations.fancytrack: unknown key; accepted keys: adobe, amplitude"});
}

test "diagnostics come in document order and all at once" {
    try expectKey("\"appearance\":{\"default\":\"x\"},\"banner\":{},\"seo\":{\"indexing\":\"y\"}", &.{ "appearance.default", "banner.content", "seo.indexing" });
}

test "wrong container types name the expected shape" {
    try expectDiags("{\"theme\":\"mint\",\"name\":\"A\",\"colors\":\"red\",\"navigation\":{\"pages\":[]}}", &.{"colors: expected an object with keys: primary, light, dark, found a string"});
    try expectKey("\"redirects\":{}", &.{"redirects: expected an array of an object with keys: source, destination, permanent, found an object"});
}

test "defaults come from the table, the file wins" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const root = try std.json.parseFromSliceLeaky(Value, a, min_valid, .{});
    try std.testing.expectEqualStrings("system", get(a, root, "appearance.default").?.string);
    try std.testing.expectEqual(false, get(a, root, "appearance.strict").?.bool);
    try std.testing.expectEqualStrings("fontawesome", get(a, root, "icons.library").?.string);
    try std.testing.expectEqualStrings("navigable", get(a, root, "seo.indexing").?.string);
    try std.testing.expectEqual(true, get(a, root, "api.playground.proxy").?.bool);
    try std.testing.expectEqual(@as(i64, 1), get(a, root, "version").?.integer);
    try std.testing.expectEqualStrings("header", get(a, root, "contextual.display").?.string);
    try std.testing.expect(get(a, root, "thumbnails.preset") == null);
    try std.testing.expect(get(a, root, "banner.type") == null);
    try std.testing.expect(get(a, root, "fonts") == null);
    const set = try std.json.parseFromSliceLeaky(Value, a,
        \\{"theme":"willow","version":2,"appearance":{"default":"dark"},"banner":{"content":"x"},"errors":{"404":{}},"integrations":{"onetrust":{"domainScript":"d"}}}
    , .{});
    try std.testing.expectEqualStrings("dark", get(a, set, "appearance.default").?.string);
    try std.testing.expectEqualStrings("toc", get(a, set, "contextual.display").?.string);
    try std.testing.expectEqualStrings("ruled", get(a, set, "thumbnails.preset").?.string);
    try std.testing.expectEqualStrings("info", get(a, set, "banner.type").?.string);
    try std.testing.expectEqual(true, get(a, set, "errors.404.redirect").?.bool);
    try std.testing.expectEqualStrings("C0002", get(a, set, "integrations.onetrust.categoryId").?.string);
    const legacy = try std.json.parseFromSliceLeaky(Value, a, "{\"themeVersion\":2}", .{});
    try std.testing.expectEqual(@as(i64, 2), get(a, legacy, "version").?.integer);
}

test "the documented examples validate" {
    try expectDiags(min_valid, &.{});
}
