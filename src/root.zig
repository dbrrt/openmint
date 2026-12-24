//! OpenMint turns a Mintlify-style docs directory into a static site.
pub const markdown = @import("markdown.zig");
pub const config = @import("config.zig");
pub const docs_ref = @import("docs_ref.zig");
pub const pipeline = @import("pipeline.zig");
pub const server = @import("server.zig");
pub const starter = @import("starter.zig");
pub const dashboard = @import("dashboard.zig");
pub const cli_serve = @import("cli_serve.zig");
pub const version = "0.1.0";

test {
    _ = @import("export.zig");
    _ = @import("feed.zig");
    _ = @import("switchers.zig");
    _ = @import("themes.zig");
    _ = @import("extra_pages.zig");
    _ = @import("dashboard/store.zig");
    _ = @import("dashboard/auth.zig");
    _ = @import("dashboard/http.zig");
    _ = @import("dashboard/assets.zig");
    _ = @import("dashboard/shell.zig");
    _ = @import("dashboard/routes.zig");
    _ = @import("dashboard/projects.zig");
    _ = @import("dashboard/sites.zig");
    _ = @import("dashboard/publishes.zig");
    _ = @import("dashboard/hooks.zig");
    _ = @import("document.zig");
    _ = @import("docs_ref.zig");
    _ = @import("docs_schema.zig");
}
