const express = require("express");
const path = require("path");

const app = express();
const PORT = Number(process.env.PORT) || 3000;
const HOST = "0.0.0.0";

const entryFile = path.join(__dirname, "auto.html");

app.get(["/", "/auto.html", "/index.html"], (_req, res) => {
  res.sendFile(entryFile);
});

app.get(/.*/, (_req, res) => {
  res.status(404).type("text/plain").send("Not found");
});

app.listen(PORT, HOST, () => {
  console.log(`CHRONOFACE server listening on http://${HOST}:${PORT}`);
});
