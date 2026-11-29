const mongoose = require("mongoose");
const dns = require("node:dns");

dns.setServers(["1.1.1.1", "8.8.8.8"]);

async function connectDB() {
  const MONGO_URI = process.env.MONGO_URI || "mongodb://localhost:27017/examen";
  try {
    await mongoose.connect(MONGO_URI);
    console.log(
      ">>> [Mongoose] Conexión establecida con éxito a MongoDB Atlas <<<",
    );
  } catch (err) {
    console.error(">>> [Mongoose] Error crítico de conexión:", err.message);
  }
}

module.exports = connectDB;
