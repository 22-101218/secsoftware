/**
 * Database Configuration
 * 
 * Connects to MongoDB using Mongoose.
 * Uses the MONGODB_URI environment variable for the connection string.
 * Includes error handling and connection status logging.
 * Configures connection pooling for production readiness.
 */

const mongoose = require('mongoose');

const connectDB = async () => {
  try {
    const conn = await mongoose.connect(process.env.MONGODB_URI, {
      // Connection pooling for better performance
      maxPoolSize: 20,
      minPoolSize: 5,
      serverSelectionTimeoutMS: 5000,
    });
    console.log(`✅ MongoDB connected: ${conn.connection.host}`);
  } catch (error) {
    console.error(`❌ MongoDB connection error: ${error.message}`);
    process.exit(1);
  }
};

module.exports = connectDB;
