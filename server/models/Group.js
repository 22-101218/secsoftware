/**
 * Group Model
 * 
 * Stores group chat information.
 * Each group has a name, admin (creator), and list of member IDs.
 */

const mongoose = require('mongoose');

const groupSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: [true, 'Group name is required'],
      trim: true,
      minlength: [2, 'Group name must be at least 2 characters'],
      maxlength: [50, 'Group name cannot exceed 50 characters'],
    },
    admin: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'User',
      required: true,
    },
    members: [
      {
        type: mongoose.Schema.Types.ObjectId,
        ref: 'User',
      },
    ],
    avatarColor: {
      type: String,
      default: function () {
        const colors = ['#6C5CE7', '#00B894', '#E17055', '#0984E3', '#E84393', '#00CEC9'];
        return colors[Math.floor(Math.random() * colors.length)];
      },
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Group', groupSchema);
