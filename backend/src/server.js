'use strict';
const mongoose = require('mongoose');
const { createApp } = require('./app');

const PORT = process.env.PORT || 4000;
const MONGODB_URI = process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017/ak-traders-nodex';

if (!process.env.JWT_ACCESS_SECRET || !process.env.JWT_REFRESH_SECRET) {
  console.warn('[warn] JWT_ACCESS_SECRET / JWT_REFRESH_SECRET not set — using development defaults. Set them in production.');
}

async function main() {
  await mongoose.connect(MONGODB_URI);
  console.log('Connected to MongoDB');
  const app = createApp();
  app.listen(PORT, () => console.log(`AK Traders NodeX backend listening on :${PORT}`));
}

main().catch((err) => {
  console.error('Failed to start:', err);
  process.exit(1);
});
