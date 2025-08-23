<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Mayed's YouTube Tracker</title>
  <style>
    body {
      font-family: Arial, sans-serif;
      background: #111;
      color: #eee;
      text-align: center;
      padding-top: 50px;
    }
    .box {
      background: #222;
      padding: 20px;
      border-radius: 10px;
      display: inline-block;
    }
    h1 {
      color: #00ffe1;
    }
  </style>
</head>
<body>
  <div class="box">
    <h1>📺 Mayed's YouTube Tracker</h1>
    <p id="subs">Loading subscriber count...</p>
    <p id="time">Loading Dubai time...</p>
  </div>

  <script>
    const API_KEY = "AIzaSyAC6coIbl6tNrwKc9G7x0B3WmDy3YYnq3o";
    const CHANNEL_ID = "UCgngH50KSJvfzKB-wCiwleQ";

    async function fetchSubs() {
      const url = `https://www.googleapis.com/youtube/v3/channels?part=statistics&id=${CHANNEL_ID}&key=${API_KEY}`;
      const res = await fetch(url);
      const data = await res.json();
      const subs = data.items[0].statistics.subscriberCount;
      document.getElementById("subs").textContent = `Subscribers: ${subs}`;
    }

    function updateDubaiTime() {
      const now = new Date();
      const dubaiOffset = 4 * 60; // GMT+4
      const utc = now.getTime() + (now.getTimezoneOffset() * 60000);
      const dubaiTime = new Date(utc + (dubaiOffset * 60000));
      document.getElementById("time").textContent = `Dubai Time: ${dubaiTime.toLocaleString()}`;
    }

    fetchSubs();
    updateDubaiTime();
    setInterval(updateDubaiTime, 1000); // live clock
  </script>
</body>
</html>

