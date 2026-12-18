const express = require("express");
const multer = require("multer");
const cors = require("cors");
const { createClient } = require("@supabase/supabase-js");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const app = express();
const PORT = Number(process.env.PORT || 3000);
const UPLOAD_DIR = path.resolve(process.env.UPLOAD_DIR || "/uploads");
const ADMIN_UID = process.env.ADMIN_USER_ID;
const ALLOWED_ORIGINS = (process.env.ALLOWED_ORIGINS || "https://stevegit22.github.io")
  .split(",").map(x => x.trim()).filter(Boolean);

if (!process.env.SUPABASE_URL || !process.env.SUPABASE_PUBLISHABLE_KEY || !ADMIN_UID) {
  throw new Error("Missing required Supabase or admin environment variables.");
}
fs.mkdirSync(UPLOAD_DIR, { recursive: true });

const supabasePublic = createClient(
  process.env.SUPABASE_URL,
  process.env.SUPABASE_PUBLISHABLE_KEY,
  { auth: { persistSession: false, autoRefreshToken: false } }
);

app.use(cors({
  origin(origin, callback) {
    if (!origin || ALLOWED_ORIGINS.includes(origin)) return callback(null, true);
    return callback(new Error("Origin not allowed"));
  },
  methods: ["GET", "POST", "DELETE", "OPTIONS"],
  allowedHeaders: ["Authorization", "Content-Type"]
}));
app.use(express.json());

function getToken(req) {
  const header = req.headers.authorization || "";
  return header.startsWith("Bearer ") ? header.slice(7) : "";
}

async function authenticate(req, res, next) {
  try {
    const token = getToken(req);
    if (!token) return res.status(401).json({ error: "Login required" });
    const { data, error } = await supabasePublic.auth.getUser(token);
    if (error || !data.user) return res.status(401).json({ error: "Invalid or expired login" });
    req.user = data.user;
    req.token = token;
    req.userSupabase = createClient(
      process.env.SUPABASE_URL,
      process.env.SUPABASE_PUBLISHABLE_KEY,
      { global: { headers: { Authorization: "Bearer " + token } },
        auth: { persistSession: false, autoRefreshToken: false } }
    );
    next();
  } catch {
    return res.status(401).json({ error: "Authentication failed" });
  }
}

function requireAdmin(req, res, next) {
  if (req.user.id !== ADMIN_UID) return res.status(403).json({ error: "Admin access only" });
  next();
}

function cleanFolder(value, fallback) {
  const cleaned = String(value || "").normalize("NFKC")
    .replaceAll("/", "").replaceAll(String.fromCharCode(92), "").replaceAll(String.fromCharCode(0), "")
    .replace(/[^a-zA-Z0-9 _-]/g, "")
    .trim().replace(/\s+/g, " ");
  return cleaned || fallback;
}

function gradeFolder(grade, level) {
  const g = String(grade || "").trim();
  const map = {
    "First Primary": "Grade 1", "Second Primary": "Grade 2",
    "Third Primary": "Grade 3", "Fourth Primary": "Grade 4",
    "Fifth Primary": "Grade 5", "Sixth Primary": "Grade 6",
    "First Preparatory": "Grade 7", "Second Preparatory": "Grade 8",
    "Third Preparatory": "Grade 9",
    "First Secondary": "Grade 10", "Second Secondary": "Grade 11",
    "Third Secondary": "Grade 12"
  };
  if (map[g]) return map[g];
  const match = g.match(/[0-9]+/);
  return match ? "Grade " + match[1] : cleanFolder(g, cleanFolder(level, "Other"));
}

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 50 * 1024 * 1024, files: 1 },
  fileFilter(req, file, cb) {
    const ok = file.mimetype === "application/pdf" || path.extname(file.originalname).toLowerCase() === ".pdf";
    cb(ok ? null : new Error("PDF files only"), ok);
  }
});

function storedFilePath(storagePath) {
  if (typeof storagePath !== "string" || !storagePath.startsWith("hdd:")) return null;
  const relative = storagePath.slice(4);
  const full = path.resolve(UPLOAD_DIR, relative);
  if (!full.startsWith(UPLOAD_DIR + path.sep)) return null;
  return full;
}

app.get("/", (req, res) => res.json({ ok: true, service: "TalebGo API" }));

app.post("/revisions/upload", authenticate, requireAdmin, upload.single("file"), async (req, res) => {
  let savedPath;
  try {
    const { title, description, education_level, grade, subject, term, material_type, published } = req.body;
    if (!req.file) return res.status(400).json({ error: "PDF file required" });
    if (!req.file.buffer.subarray(0, 5).equals(Buffer.from("%PDF-"))) {
      return res.status(400).json({ error: "The uploaded file is not a valid PDF" });
    }
    if (!title || !education_level || !grade || !subject) {
      return res.status(400).json({ error: "Title, education level, grade and subject are required" });
    }

    const gradeName = gradeFolder(grade, education_level);
    const subjectName = cleanFolder(subject, "Other");
    const directory = path.resolve(UPLOAD_DIR, gradeName, subjectName);
    if (!directory.startsWith(UPLOAD_DIR + path.sep)) {
      return res.status(400).json({ error: "Invalid folder name" });
    }
    await fs.promises.mkdir(directory, { recursive: true });

    const originalName = path.basename(req.file.originalname).replace(/[^a-zA-Z0-9._-]/g, "_").slice(-100) || "revision.pdf";
    const filename = crypto.randomUUID() + "-" + originalName;
    savedPath = path.join(directory, filename);
    await fs.promises.writeFile(savedPath, req.file.buffer, { flag: "wx", mode: 0o640 });

    const relativePath = path.relative(UPLOAD_DIR, savedPath).split(path.sep).join("/");
    const { data, error } = await req.userSupabase.from("revisions").insert({
      title: String(title).trim(),
      description: description ? String(description).trim() : null,
      education_level,
      grade,
      subject,
      term: term || null,
      material_type: material_type || "PDF",
      storage_path: "hdd:" + relativePath,
      published: published === "true",
      created_by: req.user.id
    }).select().single();

    if (error) throw error;
    return res.status(201).json({ success: true, revision: data, folder: gradeName + "/" + subjectName });
  } catch (error) {
    if (savedPath) await fs.promises.unlink(savedPath).catch(() => {});
    return res.status(400).json({ error: error.message || "Upload failed" });
  }
});

app.get("/revisions/:id/download", authenticate, async (req, res) => {
  try {
    const { data: row, error } = await req.userSupabase
      .from("revisions").select("storage_path,title").eq("id", req.params.id).single();
    if (error || !row) return res.status(404).json({ error: "Revision not found or not available to this account" });

    const filePath = storedFilePath(row.storage_path);
    if (!filePath) return res.status(404).json({ error: "This revision is stored in the legacy library" });
    const stat = await fs.promises.stat(filePath).catch(() => null);
    if (!stat || !stat.isFile()) return res.status(404).json({ error: "PDF file not found on server" });

    res.setHeader("Content-Type", "application/pdf");
    res.setHeader("Content-Length", stat.size);
    res.setHeader("Content-Disposition", 'inline; filename="' + path.basename(filePath).replace(/["\\r\\n]/g, "_") + '"');
    res.setHeader("X-Content-Type-Options", "nosniff");
    fs.createReadStream(filePath).pipe(res);
  } catch {
    res.status(500).json({ error: "Could not open this PDF" });
  }
});

app.delete("/revisions/:id", authenticate, requireAdmin, async (req, res) => {
  try {
    const { data: row, error: readError } = await req.userSupabase
      .from("revisions").select("storage_path").eq("id", req.params.id).single();
    if (readError || !row) return res.status(404).json({ error: "Revision not found" });

    const { error } = await req.userSupabase.from("revisions").delete().eq("id", req.params.id);
    if (error) return res.status(400).json({ error: error.message });

    const filePath = storedFilePath(row.storage_path);
    if (filePath) await fs.promises.unlink(filePath).catch(() => {});
    return res.json({ success: true });
  } catch {
    return res.status(500).json({ error: "Could not delete this revision" });
  }
});

app.use((err, req, res, next) => {
  const status = err instanceof multer.MulterError ? 400 : 400;
  res.status(status).json({ error: err.message || "Request failed" });
});

app.listen(PORT, "0.0.0.0", () => {
  console.log("TalebGo API listening on port " + PORT);
});
