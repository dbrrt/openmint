const std = @import("std");
const util = @import("util.zig");

fn wrap(comptime body: []const u8) []const u8 {
    return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"1em\" height=\"1em\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\">" ++ body ++ "</svg>";
}

const table = std.StaticStringMap([]const u8).initComptime(.{
    .{ "rocket", wrap("<path d=\"M4.5 16.5c-1.5 1.26-2 5-2 5s3.74-.5 5-2c.71-.84.7-2.13-.09-2.91a2.18 2.18 0 0 0-2.91-.09z\"/><path d=\"m12 15-3-3a22 22 0 0 1 2-3.95A12.88 12.88 0 0 1 22 2c0 2.72-.78 7.5-6 11a22.35 22.35 0 0 1-4 2z\"/><path d=\"M9 12H4s.55-3.03 2-4c1.62-1.08 5 0 5 0\"/><path d=\"M12 15v5s3.03-.55 4-2c1.08-1.62 0-5 0-5\"/>") },
    .{ "pause", wrap("<rect x=\"6\" y=\"4\" width=\"4\" height=\"16\" rx=\"1\"/><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\" rx=\"1\"/>") },
    .{ "book", wrap("<path d=\"M4 19.5A2.5 2.5 0 0 1 6.5 17H20\"/><path d=\"M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z\"/>") },
    .{ "book-open", wrap("<path d=\"M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z\"/><path d=\"M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z\"/>") },
    .{ "pencil", wrap("<path d=\"M12 20h9\"/><path d=\"M16.5 3.5a2.12 2.12 0 0 1 3 3L7 19l-4 1 1-4Z\"/>") },
    .{ "code", wrap("<polyline points=\"16 18 22 12 16 6\"/><polyline points=\"8 6 2 12 8 18\"/>") },
    .{ "terminal", wrap("<polyline points=\"4 17 10 11 4 5\"/><line x1=\"12\" x2=\"20\" y1=\"19\" y2=\"19\"/>") },
    .{ "square-terminal", wrap("<path d=\"m7 11 2-2-2-2\"/><path d=\"M11 13h4\"/><rect width=\"18\" height=\"18\" x=\"3\" y=\"3\" rx=\"2\" ry=\"2\"/>") },
    .{ "zap", wrap("<polygon points=\"13 2 3 14 12 14 11 22 21 10 12 10 13 2\"/>") },
    .{ "shield", wrap("<path d=\"M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z\"/>") },
    .{ "settings", wrap("<path d=\"M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z\"/><circle cx=\"12\" cy=\"12\" r=\"3\"/>") },
    .{ "search", wrap("<circle cx=\"11\" cy=\"11\" r=\"8\"/><path d=\"m21 21-4.3-4.3\"/>") },
    .{ "sun", wrap("<circle cx=\"12\" cy=\"12\" r=\"4\"/><path d=\"M12 2v2\"/><path d=\"M12 20v2\"/><path d=\"m4.93 4.93 1.41 1.41\"/><path d=\"m17.66 17.66 1.41 1.41\"/><path d=\"M2 12h2\"/><path d=\"M20 12h2\"/><path d=\"m6.34 17.66-1.41 1.41\"/><path d=\"m19.07 4.93-1.41 1.41\"/>") },
    .{ "moon", wrap("<path d=\"M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z\"/>") },
    .{ "menu", wrap("<line x1=\"4\" x2=\"20\" y1=\"12\" y2=\"12\"/><line x1=\"4\" x2=\"20\" y1=\"6\" y2=\"6\"/><line x1=\"4\" x2=\"20\" y1=\"18\" y2=\"18\"/>") },
    .{ "ellipsis", wrap("<circle cx=\"5\" cy=\"12\" r=\"1\"/><circle cx=\"12\" cy=\"12\" r=\"1\"/><circle cx=\"19\" cy=\"12\" r=\"1\"/>") },
    .{ "x", wrap("<path d=\"M18 6 6 18\"/><path d=\"m6 6 12 12\"/>") },
    .{ "check", wrap("<path d=\"M20 6 9 17l-5-5\"/>") },
    .{ "info", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"M12 16v-4\"/><path d=\"M12 8h.01\"/>") },
    .{ "alert-triangle", wrap("<path d=\"m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z\"/><path d=\"M12 9v4\"/><path d=\"M12 17h.01\"/>") },
    .{ "alert-circle", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><line x1=\"12\" x2=\"12\" y1=\"8\" y2=\"12\"/><line x1=\"12\" x2=\"12.01\" y1=\"16\" y2=\"16\"/>") },
    .{ "chevron-right", wrap("<path d=\"m9 18 6-6-6-6\"/>") },
    .{ "chevron-down", wrap("<path d=\"m6 9 6 6 6-6\"/>") },
    .{ "arrow-right", wrap("<path d=\"M5 12h14\"/><path d=\"m12 5 7 7-7 7\"/>") },
    .{ "external-link", wrap("<path d=\"M15 3h6v6\"/><path d=\"M10 14 21 3\"/><path d=\"M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6\"/>") },
    .{ "copy", wrap("<rect width=\"14\" height=\"14\" x=\"8\" y=\"8\" rx=\"2\" ry=\"2\"/><path d=\"M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2\"/>") },
    .{ "github", wrap("<path d=\"M15 22v-4a4.8 4.8 0 0 0-1-3.5c3 0 6-2 6-5.5.08-1.25-.27-2.48-1-3.5.28-1.15.28-2.35 0-3.5 0 0-1 0-3 1.5-2.64-.5-5.36-.5-8 0C6 2 5 2 5 2c-.3 1.15-.3 2.35 0 3.5A5.403 5.403 0 0 0 4 9c0 3.5 3 5.5 6 5.5-.39.49-.68 1.05-.85 1.65-.17.6-.22 1.23-.15 1.85v4\"/><path d=\"M9 18c-4.51 2-5-2-7-2\"/>") },
    .{ "file", wrap("<path d=\"M14.5 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7.5L14.5 2z\"/><polyline points=\"14 2 14 8 20 8\"/>") },
    .{ "folder", wrap("<path d=\"M4 20h16a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.93a2 2 0 0 1-1.66-.9l-.82-1.2A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13c0 1.1.9 2 2 2Z\"/>") },
    .{ "layers", wrap("<polygon points=\"12 2 2 7 12 12 22 7 12 2\"/><polyline points=\"2 17 12 22 22 17\"/><polyline points=\"2 12 12 17 22 12\"/>") },
    .{ "box", wrap("<path d=\"M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z\"/><path d=\"m3.3 7 8.7 5 8.7-5\"/><path d=\"M12 22V12\"/>") },
    .{ "sparkles", wrap("<path d=\"m12 3-1.9 5.8a2 2 0 0 1-1.3 1.3L3 12l5.8 1.9a2 2 0 0 1 1.3 1.3L12 21l1.9-5.8a2 2 0 0 1 1.3-1.3L21 12l-5.8-1.9a2 2 0 0 1-1.3-1.3Z\"/>") },
    .{ "key", wrap("<circle cx=\"7.5\" cy=\"15.5\" r=\"5.5\"/><path d=\"m21 2-9.6 9.6\"/><path d=\"m15.5 7.5 3 3L22 7l-3-3\"/>") },
    .{ "globe", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20\"/><path d=\"M2 12h20\"/>") },
    .{ "cloud", wrap("<path d=\"M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z\"/>") },
    .{ "play", wrap("<polygon points=\"6 3 20 12 6 21 6 3\"/>") },
    .{ "list", wrap("<line x1=\"8\" x2=\"21\" y1=\"6\" y2=\"6\"/><line x1=\"8\" x2=\"21\" y1=\"12\" y2=\"12\"/><line x1=\"8\" x2=\"21\" y1=\"18\" y2=\"18\"/><line x1=\"3\" x2=\"3.01\" y1=\"6\" y2=\"6\"/><line x1=\"3\" x2=\"3.01\" y1=\"12\" y2=\"12\"/><line x1=\"3\" x2=\"3.01\" y1=\"18\" y2=\"18\"/>") },
    .{ "braces", wrap("<path d=\"M8 3H7a2 2 0 0 0-2 2v5a2 2 0 0 1-2 2 2 2 0 0 1 2 2v5c0 1.1.9 2 2 2h1\"/><path d=\"M16 21h1a2 2 0 0 0 2-2v-5c0-1.1.9-2 2-2a2 2 0 0 1-2-2V5a2 2 0 0 0-2-2h-1\"/>") },
    .{ "users", wrap("<path d=\"M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2\"/><circle cx=\"9\" cy=\"7\" r=\"4\"/><path d=\"M22 21v-2a4 4 0 0 0-3-3.87\"/><path d=\"M16 3.13a4 4 0 0 1 0 7.75\"/>") },
    .{ "cpu", wrap("<rect x=\"4\" y=\"4\" width=\"16\" height=\"16\" rx=\"2\"/><rect x=\"9\" y=\"9\" width=\"6\" height=\"6\"/><path d=\"M15 2v2\"/><path d=\"M15 20v2\"/><path d=\"M2 15h2\"/><path d=\"M2 9h2\"/><path d=\"M20 15h2\"/><path d=\"M20 9h2\"/><path d=\"M9 2v2\"/><path d=\"M9 20v2\"/>") },
    .{ "database", wrap("<ellipse cx=\"12\" cy=\"5\" rx=\"9\" ry=\"3\"/><path d=\"M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5\"/><path d=\"M3 12c0 1.66 4 3 9 3s9-1.34 9-3\"/>") },
    .{ "life-buoy", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><circle cx=\"12\" cy=\"12\" r=\"4\"/><line x1=\"4.93\" x2=\"9.17\" y1=\"4.93\" y2=\"9.17\"/><line x1=\"14.83\" x2=\"19.07\" y1=\"14.83\" y2=\"19.07\"/><line x1=\"14.83\" x2=\"19.07\" y1=\"9.17\" y2=\"4.93\"/><line x1=\"4.93\" x2=\"9.17\" y1=\"19.07\" y2=\"14.83\"/>") },
    .{ "message", wrap("<path d=\"M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z\"/>") },
    .{ "lightbulb", wrap("<path d=\"M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5\"/><path d=\"M9 18h6\"/><path d=\"M10 22h4\"/>") },
    .{ "package", wrap("<path d=\"m7.5 4.27 9 5.15\"/><path d=\"M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z\"/><path d=\"m3.3 7 8.7 5 8.7-5\"/><path d=\"M12 22V12\"/>") },
    .{ "wrench", wrap("<path d=\"M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z\"/>") },
    .{ "house", wrap("<path d=\"M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8\"/><path d=\"M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z\"/>") },
    .{ "home", wrap("<path d=\"M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8\"/><path d=\"M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z\"/>") },
    .{ "api", wrap("<path d=\"M4 13h6\"/><path d=\"M4 17h6\"/><path d=\"M10 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9l-6-6z\"/><path d=\"M14 3v6h6\"/>") },
    .{ "notebook", wrap("<path d=\"M2 6h4\"/><path d=\"M2 10h4\"/><path d=\"M2 14h4\"/><path d=\"M2 18h4\"/><rect width=\"16\" height=\"20\" x=\"4\" y=\"2\" rx=\"2\"/><path d=\"M16 2v20\"/>") },
    .{ "palette", wrap("<circle cx=\"13.5\" cy=\"6.5\" r=\".5\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"10.5\" r=\".5\" fill=\"currentColor\"/><circle cx=\"8.5\" cy=\"7.5\" r=\".5\" fill=\"currentColor\"/><circle cx=\"6.5\" cy=\"12.5\" r=\".5\" fill=\"currentColor\"/><path d=\"M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2z\"/>") },
    .{ "server", wrap("<rect width=\"20\" height=\"8\" x=\"2\" y=\"2\" rx=\"2\" ry=\"2\"/><rect width=\"20\" height=\"8\" x=\"2\" y=\"14\" rx=\"2\" ry=\"2\"/><line x1=\"6\" x2=\"6.01\" y1=\"6\" y2=\"6\"/><line x1=\"6\" x2=\"6.01\" y1=\"18\" y2=\"18\"/>") },
    .{ "bot", wrap("<path d=\"M12 8V4H8\"/><rect width=\"16\" height=\"12\" x=\"4\" y=\"8\" rx=\"2\"/><path d=\"M2 14h2\"/><path d=\"M20 14h2\"/><path d=\"M15 13v2\"/><path d=\"M9 13v2\"/>") },
    .{ "flag", wrap("<path d=\"M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z\"/><line x1=\"4\" x2=\"4\" y1=\"22\" y2=\"15\"/>") },
    .{ "download", wrap("<path d=\"M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4\"/><polyline points=\"7 10 12 15 17 10\"/><line x1=\"12\" x2=\"12\" y1=\"15\" y2=\"3\"/>") },
    .{ "link", wrap("<path d=\"M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71\"/><path d=\"M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71\"/>") },
    .{ "hash", wrap("<line x1=\"4\" x2=\"20\" y1=\"9\" y2=\"9\"/><line x1=\"4\" x2=\"20\" y1=\"15\" y2=\"15\"/><line x1=\"10\" x2=\"8\" y1=\"3\" y2=\"21\"/><line x1=\"16\" x2=\"14\" y1=\"3\" y2=\"21\"/>") },
    .{ "tag", wrap("<path d=\"M12 2H2v10l9.29 9.29c.94.94 2.48.94 3.42 0l6.58-6.58c.94-.94.94-2.48 0-3.42L12 2Z\"/><path d=\"M7 7h.01\"/>") },
    .{ "clock", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><polyline points=\"12 6 12 12 16 14\"/>") },
    .{ "star", wrap("<polygon points=\"12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2\"/>") },
    .{ "bug", wrap("<path d=\"m8 2 1.88 1.88\"/><path d=\"M14.12 3.88 16 2\"/><path d=\"M9 7.13v-1a3.003 3.003 0 1 1 6 0v1\"/><path d=\"M12 20c-3.3 0-6-2.7-6-6v-3a4 4 0 0 1 4-4h4a4 4 0 0 1 4 4v3c0 3.3-2.7 6-6 6\"/><path d=\"M12 20v-9\"/><path d=\"M6.53 9C4.6 8.8 3 7.1 3 5\"/><path d=\"M6 13H2\"/><path d=\"M3 21c0-2.1 1.7-3.9 3.8-4\"/><path d=\"M20.97 5c0 2.1-1.6 3.8-3.5 4\"/><path d=\"M22 13h-4\"/><path d=\"M17.2 17c2.1.1 3.8 1.9 3.8 4\"/>") },
    .{ "paper-plane", wrap("<path d=\"M21 3 3 10l7 4 4 7Z\"/><path d=\"M21 3 10 14\"/>") },
    .{ "route", wrap("<path d=\"M8 19h8a3.5 3.5 0 0 0 0-7H9a3.5 3.5 0 0 1 0-7h6\"/><circle cx=\"5.5\" cy=\"19\" r=\"2.5\"/><circle cx=\"17.5\" cy=\"5\" r=\"2.5\"/>") },
    .{ "inbox", wrap("<path d=\"M3 13 5.5 5h13L21 13v5a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z\"/><path d=\"M3 13h5l1.5 3h5l1.5-3h5\"/>") },
    .{ "bullhorn", wrap("<path d=\"M4 9h4l11-5v15L8 14H4a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1Z\"/><path d=\"M7 14l1.5 6H11l-1-5\"/>") },
    .{ "pen-ruler", wrap("<path d=\"M4 20l1-4L16 5l3 3L8 19Z\"/><path d=\"M14 7l3 3\"/><path d=\"M4 8l4-4 4 4\"/><path d=\"M16 12l4 4-4 4-4-4\"/>") },
    .{ "building", wrap("<rect x=\"5\" y=\"3\" width=\"14\" height=\"18\" rx=\"2\"/><path d=\"M9 7h1\"/><path d=\"M14 7h1\"/><path d=\"M9 11h1\"/><path d=\"M14 11h1\"/><path d=\"M10 21v-5h4v5\"/>") },
    .{ "chart-simple", wrap("<rect x=\"3\" y=\"13\" width=\"4\" height=\"7\" rx=\"1\"/><rect x=\"10\" y=\"4\" width=\"4\" height=\"16\" rx=\"1\"/><rect x=\"17\" y=\"9\" width=\"4\" height=\"11\" rx=\"1\"/>") },
    .{ "briefcase", wrap("<rect x=\"3\" y=\"7\" width=\"18\" height=\"13\" rx=\"2\"/><path d=\"M9 7V4h6v3\"/><path d=\"M3 13h18\"/><path d=\"M12 12v2\"/>") },
    .{ "toggle-on", wrap("<rect x=\"2\" y=\"6\" width=\"20\" height=\"12\" rx=\"6\"/><circle cx=\"16\" cy=\"12\" r=\"2.5\"/>") },
    .{ "puzzle-piece", wrap("<path d=\"M4 8h4.5V6a2 2 0 1 1 4 0v2H17v4.5h2a2 2 0 1 1 0 4h-2V21H4v-4.5h1.5a2 2 0 1 0 0-4H4Z\"/>") },
    .{ "user", wrap("<circle cx=\"12\" cy=\"8\" r=\"4\"/><path d=\"M4 21a8 8 0 0 1 16 0\"/>") },
    .{ "webhook", wrap("<circle cx=\"12\" cy=\"6\" r=\"3\"/><circle cx=\"6\" cy=\"17\" r=\"3\"/><circle cx=\"18\" cy=\"17\" r=\"3\"/><path d=\"M10.6 8.7 7.4 14.3\"/><path d=\"M13.4 8.7l3.2 5.6\"/><path d=\"M9 17h6\"/>") },
    .{ "cubes", wrap("<path d=\"M12 3l4 2.2v4.6L12 12 8 9.800V5.200Z\"/><path d=\"M7 12l4 2.200v4.600L7 21l-4-2.200v-4.600Z\"/><path d=\"M17 12l4 2.200v4.600L17 21l-4-2.200v-4.600Z\"/>") },
    .{ "list-check", wrap("<path d=\"M3 6l1.500 1.500L7 5\"/><path d=\"M3 12l1.500 1.500L7 11\"/><path d=\"M3 18l1.500 1.500L7 17\"/><path d=\"M11 6h10\"/><path d=\"M11 12h10\"/><path d=\"M11 18h10\"/>") },
    .{ "microchip", wrap("<rect x=\"6\" y=\"6\" width=\"12\" height=\"12\" rx=\"2\"/><rect x=\"10\" y=\"10\" width=\"4\" height=\"4\"/><path d=\"M9 3v3\"/><path d=\"M15 3v3\"/><path d=\"M9 18v3\"/><path d=\"M15 18v3\"/><path d=\"M3 9h3\"/><path d=\"M3 15h3\"/><path d=\"M18 9h3\"/><path d=\"M18 15h3\"/>") },
    .{ "linkedin", wrap("<rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"/><path d=\"M8 11v6\"/><path d=\"M8 7.500v.01\"/><path d=\"M12 17v-6\"/><path d=\"M12 13.500a2.500 2.500 0 0 1 5 0V17\"/>") },
    .{ "x-twitter", wrap("<path d=\"M4 4l12 16h4L8 4Z\"/><path d=\"M4 20l6.500-7\"/><path d=\"M20 4l-6.500 7\"/>") },
    .{ "clipboard", wrap("<rect width=\"8\" height=\"4\" x=\"8\" y=\"2\" rx=\"1\"/><path d=\"M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2\"/>") },
    .{ "chevrons-up-down", wrap("<path d=\"m7 15 5 5 5-5\"/><path d=\"m7 9 5-5 5 5\"/>") },
    .{ "arrow-up-right", wrap("<path d=\"M7 7h10v10\"/><path d=\"M7 17 17 7\"/>") },
    .{ "arrow-left", wrap("<path d=\"M19 12H5\"/><path d=\"m12 19-7-7 7-7\"/>") },
    .{ "folder-open", wrap("<path d=\"m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2\"/>") },
    .{ "plus", wrap("<path d=\"M5 12h14\"/><path d=\"M12 5v14\"/>") },
    .{ "zoom-in", wrap("<circle cx=\"11\" cy=\"11\" r=\"8\"/><path d=\"m21 21-4.35-4.35\"/><path d=\"M11 8v6\"/><path d=\"M8 11h6\"/>") },
    .{ "zoom-out", wrap("<circle cx=\"11\" cy=\"11\" r=\"8\"/><path d=\"m21 21-4.35-4.35\"/><path d=\"M8 11h6\"/>") },
    .{ "maximize", wrap("<path d=\"M15 3h6v6\"/><path d=\"m21 3-7 7\"/><path d=\"M9 21H3v-6\"/><path d=\"m3 21 7-7\"/>") },
    .{ "rss", wrap("<path d=\"M4 11a9 9 0 0 1 9 9\"/><path d=\"M4 4a16 16 0 0 1 16 16\"/><circle cx=\"5\" cy=\"19\" r=\"1\"/>") },
    .{ "filter", wrap("<path d=\"M3 6h18\"/><path d=\"M7 12h10\"/><path d=\"M10 18h4\"/>") },
    .{ "circle-check", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"m9 12 2 2 4-4\"/>") },
    .{ "ban", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"m4.9 4.9 14.2 14.2\"/>") },
    .{ "file-text", wrap("<path d=\"M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z\"/><path d=\"M14 2v4a2 2 0 0 0 2 2h4\"/><path d=\"M8 13h8\"/><path d=\"M8 17h8\"/>") },
    .{ "credit-card", wrap("<rect width=\"20\" height=\"14\" x=\"2\" y=\"5\" rx=\"2\"/><path d=\"M2 10h20\"/>") },
    .{ "bell", wrap("<path d=\"M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9\"/><path d=\"M10.3 21a1.94 1.94 0 0 0 3.4 0\"/>") },
    .{ "contrast", wrap("<circle cx=\"12\" cy=\"12\" r=\"9\"/><path d=\"M12 3a9 9 0 0 1 0 18Z\" fill=\"currentColor\"/>") },
    .{ "alert-info-fill", wrap("<rect x=\"1\" y=\"1\" width=\"22\" height=\"22\" rx=\"3\" fill=\"currentColor\" stroke=\"none\"/><path d=\"M12 7h.01M12 11.5v5.5\" stroke=\"var(--glyph, #fff)\" stroke-width=\"2.5\"/>") },
    .{ "alert-warning-fill", wrap("<rect x=\"1\" y=\"1\" width=\"22\" height=\"22\" rx=\"3\" fill=\"currentColor\" stroke=\"none\"/><path d=\"M8 12h8\" stroke=\"var(--glyph, #fff)\" stroke-width=\"2.5\"/>") },
    .{ "alert-check-fill", wrap("<rect x=\"1\" y=\"1\" width=\"22\" height=\"22\" rx=\"3\" fill=\"currentColor\" stroke=\"none\"/><path d=\"m7.500 12.500 3 3 6-6\" stroke=\"var(--glyph, #fff)\" stroke-width=\"2.5\"/>") },
    .{ "alert-danger-fill", wrap("<rect x=\"1\" y=\"1\" width=\"22\" height=\"22\" rx=\"3\" fill=\"currentColor\" stroke=\"none\"/><path d=\"m8.500 8.500 7 7M15.500 8.500l-7 7\" stroke=\"var(--glyph, #fff)\" stroke-width=\"2.5\"/>") },
    .{ "callout-note", wrap("<path d=\"M13.4 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7.4\"/><path d=\"M2 6h4\"/><path d=\"M2 10h4\"/><path d=\"M2 14h4\"/><path d=\"M2 18h4\"/><path d=\"M21.378 5.626a1 1 0 1 0-3.004-3.004l-5.01 5.012a2 2 0 0 0-.506.854l-.837 2.87a.5.5 0 0 0 .62.62l2.87-.837a2 2 0 0 0 .854-.506z\"/>") },
    .{ "callout-info", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"M12 16v-4\"/><path d=\"M12 8h.01\"/>") },
    .{ "callout-warning", wrap("<path d=\"m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3\"/><path d=\"M12 9v4\"/><path d=\"M12 17h.01\"/>") },
    .{ "callout-check", wrap("<circle cx=\"12\" cy=\"12\" r=\"10\"/><path d=\"m16 9-5.5 5.5L8 12\"/>") },
    .{ "callout-danger", wrap("<path d=\"M12 16h.01\"/><path d=\"M12 8v4\"/><path d=\"M15.312 2a2 2 0 0 1 1.414.586l4.688 4.688A2 2 0 0 1 22 8.688v6.624a2 2 0 0 1-.586 1.414l-4.688 4.688a2 2 0 0 1-1.414.586H8.688a2 2 0 0 1-1.414-.586l-4.688-4.688A2 2 0 0 1 2 15.312V8.688a2 2 0 0 1 .586-1.414l4.688-4.688A2 2 0 0 1 8.688 2z\"/>") },
    .{ "callout-tip", wrap("<path d=\"M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5\"/><path d=\"M9 18h6\"/><path d=\"M10 22h4\"/>") },
});

pub fn markup(name: []const u8) ?[]const u8 {
    if (table.get(name)) |svg| return svg;
    // A few aliases used across Mintlify docs.
    if (util.eql(name, "warning")) return table.get("alert-triangle");
    if (util.eql(name, "danger") or util.eql(name, "circle-x")) return table.get("alert-circle");
    if (util.eql(name, "tip") or util.eql(name, "check-circle")) return table.get("check");
    if (util.eql(name, "note")) return table.get("info");
    if (util.eql(name, "github")) return table.get("github");
    return null;
}

pub fn isIconName(name: []const u8) bool {
    if (name.len == 0 or name.len > 40) return false;
    for (name) |c| {
        if (!(std.ascii.isAlphanumeric(c) or c == '-' or c == '_')) return false;
    }
    return true;
}

pub const fallback = wrap("<circle cx=\"12\" cy=\"12\" r=\"8\"/>");

pub const Library = enum {
    fontawesome,
    lucide,
    tabler,

    pub fn parse(name: []const u8) ?Library {
        return std.meta.stringToEnum(Library, name);
    }
};

/// Packed by `tools/icons.py`, which describes the format.
const packs = struct {
    const fontawesome: []const u8 = @embedFile("icons/fontawesome.txt");
    const lucide: []const u8 = @embedFile("icons/lucide.txt");
    const tabler: []const u8 = @embedFile("icons/tabler.txt");
};

/// Goes into the stylesheet of every site, as the icon licenses ask for it.
pub const credits = "/*! Icons: Font Awesome Free by Fonticons, Inc. (https://fontawesome.com/license/free, CC BY 4.0), Lucide (https://lucide.dev/license, ISC), Tabler Icons (https://tabler.io/icons, MIT) */\n";

/// Finds the line of `key` in a pack, which is sorted in byte order.
fn lookup(pack: []const u8, key: []const u8) ?[]const u8 {
    var low: usize = 0;
    var high: usize = pack.len;
    while (low < high) {
        const middle = low + (high - low) / 2;
        const start = if (std.mem.findScalarLast(u8, pack[low..middle], '\n')) |n| low + n + 1 else low;
        const end = std.mem.findScalarPos(u8, pack, start, '\n') orelse pack.len;
        const line = pack[start..end];
        const tab = std.mem.findScalar(u8, line, '\t') orelse return null;
        switch (std.mem.order(u8, line[0..tab], key)) {
            .eq => {
                const value = line[tab + 1 ..];
                // Another name of a picture; those never point at each other.
                return if (value.len > 0 and value[0] == '=') lookup(pack, value[1..]) else value;
            },
            .lt => low = end + 1,
            .gt => high = start,
        }
    }
    return null;
}

const Error = std.mem.Allocator.Error;

fn awesome(alloc: std.mem.Allocator, style: u8, name: []const u8) Error!?[]const u8 {
    var buffer: [64]u8 = undefined;
    const key = std.fmt.bufPrint(&buffer, "{c}/{s}", .{ style, name }) catch return null;
    const found = lookup(packs.fontawesome, key) orelse return null;
    const tab = std.mem.findScalar(u8, found, '\t') orelse return null;
    // Some pictures reach a little past their view box.
    return try std.fmt.allocPrint(alloc, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 {s}\" width=\"1em\" height=\"1em\" fill=\"currentColor\" overflow=\"visible\" aria-hidden=\"true\">{s}</svg>", .{ found[0..tab], found[tab + 1 ..] });
}

fn stroked(alloc: std.mem.Allocator, pack: []const u8, name: []const u8, filled: bool) Error!?[]const u8 {
    const body = lookup(pack, name) orelse return null;
    return try std.fmt.allocPrint(alloc, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" width=\"1em\" height=\"1em\" {s} aria-hidden=\"true\">{s}</svg>", .{
        if (filled) "fill=\"currentColor\"" else "fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"",
        body,
    });
}

/// Font Awesome Free has the solid and brand styles and a part of the regular
/// one. The paid styles become the free one that is closest.
fn fromAwesome(alloc: std.mem.Allocator, name: []const u8, style: []const u8) Error!?[]const u8 {
    const thin = util.ends(style, "regular") or util.ends(style, "light") or util.ends(style, "thin");
    const order: []const u8 = if (util.eql(style, "brands")) "bsr" else if (thin) "rsb" else "srb";
    for (order) |letter| if (try awesome(alloc, letter, name)) |svg| return svg;
    return null;
}

fn fromLibrary(alloc: std.mem.Allocator, library: Library, name: []const u8, style: []const u8) Error!?[]const u8 {
    return switch (library) {
        .fontawesome => fromAwesome(alloc, name, style),
        .lucide => stroked(alloc, packs.lucide, name, false),
        .tabler => stroked(alloc, packs.tabler, name, util.ends(name, "-filled")),
    };
}

/// The `<svg>` for an icon name. A name the chosen library lacks, such as a
/// paid Font Awesome icon, is looked up in the other ones.
pub fn find(alloc: std.mem.Allocator, library: Library, name: []const u8, style: []const u8) Error!?[]const u8 {
    if (!isIconName(name)) return null;
    if (try fromLibrary(alloc, library, name, style)) |svg| return svg;
    for ([_]Library{ .lucide, .tabler, .fontawesome }) |other| {
        if (other == library) continue;
        if (try fromLibrary(alloc, other, name, style)) |svg| return svg;
    }
    return markup(name);
}

/// The icon of a `footer.socials` key or a `type` of a navbar link.
pub fn social(alloc: std.mem.Allocator, key: []const u8) Error!?[]const u8 {
    const name = if (util.eql(key, "x")) "x-twitter" else if (util.eql(key, "website")) "globe" else key;
    return fromAwesome(alloc, name, "brands");
}

pub const Resolved = struct {
    /// Something `write` accepts.
    value: []const u8,
    /// False for a name that no library has.
    known: bool = true,
};

/// Reads the `icon` value an author wrote: a name, an emoji, a URL, a path, or an `<svg>`.
pub fn resolve(alloc: std.mem.Allocator, library: Library, value: []const u8, style: []const u8) Error!Resolved {
    if (util.starts(value, "<svg")) return .{ .value = try htmlSvg(alloc, value) };
    if (isIconName(value)) {
        if (try find(alloc, library, value, style)) |svg| return .{ .value = svg };
        return .{ .value = value, .known = false };
    }
    // A path without the leading slash is still a file of the project.
    if (util.isAssetExt(value) and value[0] != '/' and std.mem.find(u8, value, "://") == null) {
        const path = if (util.starts(value, "./")) value[2..] else value;
        return .{ .value = try std.fmt.allocPrint(alloc, "/{s}", .{path}) };
    }
    return .{ .value = value };
}

/// JSX spells SVG attributes in camel case and may put values in braces; HTML does neither.
fn htmlSvg(alloc: std.mem.Allocator, svg: []const u8) Error![]const u8 {
    const names = [_][2][]const u8{
        .{ "className", "class" },                    .{ "strokeWidth", "stroke-width" },           .{ "strokeLinecap", "stroke-linecap" },
        .{ "strokeLinejoin", "stroke-linejoin" },     .{ "strokeMiterlimit", "stroke-miterlimit" }, .{ "strokeDasharray", "stroke-dasharray" },
        .{ "strokeDashoffset", "stroke-dashoffset" }, .{ "strokeOpacity", "stroke-opacity" },       .{ "fillRule", "fill-rule" },
        .{ "fillOpacity", "fill-opacity" },           .{ "clipRule", "clip-rule" },                 .{ "clipPath", "clip-path" },
        .{ "stopColor", "stop-color" },               .{ "stopOpacity", "stop-opacity" },
    };
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    next: while (i < svg.len) {
        if (i > 0 and std.ascii.isWhitespace(svg[i - 1])) for (names) |name| {
            if (util.starts(svg[i..], name[0]) and util.starts(svg[i + name[0].len ..], "=")) {
                try out.appendSlice(alloc, name[1]);
                i += name[0].len;
                continue :next;
            }
        };
        if (util.starts(svg[i..], "={") and !util.starts(svg[i..], "={{")) if (std.mem.findScalarPos(u8, svg, i, '}')) |end| {
            try out.print(alloc, "=\"{s}\"", .{std.mem.trim(u8, svg[i + 2 .. end], " \"'")});
            i = end + 1;
            continue;
        };
        try out.append(alloc, svg[i]);
        i += 1;
    }
    return out.items;
}

/// Writes an icon from any of the forms the `icon` prop takes: a library name,
/// an emoji, a URL, a project path, or an inline `<svg>` element.
pub fn write(out: *std.ArrayList(u8), alloc: std.mem.Allocator, name: []const u8) std.mem.Allocator.Error!void {
    if (markup(name)) |svg| return out.appendSlice(alloc, svg);
    if (util.starts(name, "<svg")) return out.appendSlice(alloc, name);
    if (util.starts(name, "/") or util.starts(name, "http://") or util.starts(name, "https://")) {
        try out.appendSlice(alloc, "<img alt=\"\" src=\"");
        try util.appendEscaped(out, alloc, name);
        return out.appendSlice(alloc, "\">");
    }
    if (isIconName(name)) return out.appendSlice(alloc, fallback);
    try util.appendEscaped(out, alloc, name);
}

/// The same, inside the box that sizes an icon.
pub fn appendSpan(out: *std.ArrayList(u8), alloc: std.mem.Allocator, name: []const u8) std.mem.Allocator.Error!void {
    try out.appendSlice(alloc, "<span class=\"ico\" aria-hidden=\"true\">");
    try write(out, alloc, name);
    try out.appendSlice(alloc, "</span>");
}

test "icon packs" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Every line can be found, so the packs are sorted the way the search expects.
    for ([_][]const u8{ packs.fontawesome, packs.lucide, packs.tabler }) |pack| {
        var lines = std.mem.tokenizeScalar(u8, pack, '\n');
        while (lines.next()) |line| {
            const key = line[0..std.mem.findScalar(u8, line, '\t').?];
            const value = lookup(pack, key) orelse {
                std.debug.print("not found: {s}\n", .{key});
                return error.TestExpectedEqual;
            };
            try std.testing.expect(value.len > 0 and value[0] != '=');
        }
        for ([_][]const u8{ "", "0", "zzzz", "s/zzzz", "no-such-icon" }) |key| try std.testing.expect(lookup(pack, key) == null);
    }
    const Case = struct { Library, []const u8, []const u8 };
    const solid = (try fromAwesome(arena, "bell", "")).?;
    const regular = (try fromAwesome(arena, "bell", "regular")).?;
    try std.testing.expect(!util.eql(solid, regular));
    for ([_][]const u8{ "solid", "duotone", "sharp-solid", "sharp-duotone-solid" }) |style| try std.testing.expectEqualStrings(solid, (try find(arena, .fontawesome, "bell", style)).?);
    for ([_][]const u8{ "light", "thin", "sharp-regular", "sharp-light" }) |style| try std.testing.expectEqualStrings(regular, (try find(arena, .fontawesome, "bell", style)).?);
    // Regular rocket is a paid icon; github exists as a brand only; webhook is not free at all.
    for ([_]Case{ .{ .fontawesome, "rocket", "regular" }, .{ .fontawesome, "github", "" }, .{ .fontawesome, "home", "" } }) |case| {
        try std.testing.expect(std.mem.find(u8, (try find(arena, case[0], case[1], case[2])).?, "overflow") != null);
    }
    for ([_]Case{ .{ .fontawesome, "webhook", "" }, .{ .lucide, "rocket", "solid" }, .{ .tabler, "rocket", "" } }) |case| {
        try std.testing.expect(std.mem.find(u8, (try find(arena, case[0], case[1], case[2])).?, "stroke=") != null);
    }
    try std.testing.expect(std.mem.find(u8, (try find(arena, .tabler, "star-filled", "")).?, "stroke=") == null);
    try std.testing.expect(!util.eql((try find(arena, .lucide, "rocket", "")).?, (try find(arena, .tabler, "rocket", "")).?));
    for ([_][]const u8{ "x", "website", "facebook", "youtube", "discord", "slack", "github", "linkedin", "instagram", "hacker-news", "medium", "telegram", "twitter", "x-twitter", "earth-americas", "bluesky", "threads", "reddit", "podcast" }) |key| {
        try std.testing.expect(try social(arena, key) != null);
    }
}

test "icon values" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try std.testing.expect(!(try resolve(arena, .fontawesome, "no-such-icon", "")).known);
    for ([_][2][]const u8{
        .{ "images/a.svg", "/images/a.svg" },
        .{ "./a.png", "/a.png" },
        .{ "/a.svg", "/a.svg" },
        .{ "https://e.test/a.svg", "https://e.test/a.svg" },
        .{ "🚀", "🚀" },
        .{ "<svg strokeWidth={2} fillRule=\"evenodd\"><path d=\"M0 0\" strokeLinecap=\"round\"/></svg>", "<svg stroke-width=\"2\" fill-rule=\"evenodd\"><path d=\"M0 0\" stroke-linecap=\"round\"/></svg>" },
    }) |case| try std.testing.expectEqualStrings(case[1], (try resolve(arena, .fontawesome, case[0], "")).value);
}
