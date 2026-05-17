// Change this to your computer's local IP when testing on a real device.
// Run `ipconfig` (Windows) to find it — look for IPv4 under your WiFi adapter.
// Emulator: 10.0.2.2  |  Real device: 192.168.x.x
const String serverHost = '10.0.2.2';
const String apiBase = 'http://$serverHost:5000/api';
const String socketBase = 'http://$serverHost:5000';
