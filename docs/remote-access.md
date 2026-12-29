<!-- Written by `dart run tool/guide.dart` from lib/core/guide.dart. Change it there. -->

# Connect away from home

Your phone and computers can stay connected when you're out. One linked computer at home stays on
and is the meeting point. In FluidLink on that computer, open **Connect away from home**: it shows
these same steps and checks them for you.

Everything stays encrypted between your own devices. The tunnel or VPN only carries traffic it
can't read, and you can change it at any time without linking your devices again.

FluidLink waits for the tunnel at `http://localhost:47831`, on that computer only. Strangers who find the
address get an empty "not found" answer. Controlling the phone's screen still needs your home
network or a USB cable.

## Cloudflare (recommended)

Free. You need your own domain name, which has a small yearly fee.

1. **Protect your Cloudflare account.** Turn on a passkey, security key or authenticator app there. Whoever controls that account controls your connection. FluidLink can’t see this setting, so it takes your word for it.

   Page: <https://dash.cloudflare.com/profile/authentication>

2. **Make a tunnel.** Sign in to Cloudflare, open Networking, then Tunnels. Choose Create a tunnel and give it this name.

   Page: <https://dash.cloudflare.com/?to=/:account/tunnels>

   Name:

   ```
   fluidlink
   ```

3. **Run Cloudflare’s command here.** Choose this computer’s system. Cloudflare shows a command: run it in a terminal on this computer, wait until Cloudflare says it’s connected, then choose Continue. The command contains a secret, so don’t share it.

4. **Give it an address.** In the tunnel, open Routes, choose Add route, then Published application. Pick your domain and use these values.

   Page: <https://dash.cloudflare.com/?to=/:account/tunnels>

   Subdomain:

   ```
   fluidlink
   ```

   Service URL:

   ```
   http://localhost:47831
   ```

5. **Enter the address.** Type or paste it. FluidLink checks that it really leads to this computer.

No domain name? Tailscale works without one.

## Tailscale or another VPN

No domain name needed. Installs one more app on each device.

1. **Install Tailscale on this computer.** Open it and sign in. Already use WireGuard or ZeroTier? Turn it on here instead.

   Page: <https://tailscale.com/download>

2. **Install it on your other devices.** Sign in with the same account on each one. FluidLink tells them this computer’s VPN address the next time they connect at home.

   Page: <https://tailscale.com/download>

## Another tunnel

Tailscale Funnel, ngrok or a similar one. Paste its web address.

1. **Start your tunnel.** Point it at FluidLink on this computer. With Tailscale Funnel or ngrok, one of these commands does it.

   Goes to:

   ```
   http://localhost:47831
   ```

   Tailscale Funnel:

   ```
   tailscale funnel --bg 47831
   ```

   ngrok:

   ```
   ngrok http 47831
   ```

2. **Enter the address.** Type or paste it. FluidLink checks that it really leads to this computer.

## Your own tunnel server

Pangolin, frp or rathole on a server you rent.

1. **Connect this computer to your server.** Use the settings for the program your server runs. Fill in your server’s name and secret.

   Pangolin: make a site, run its command here, then add an HTTPS resource that goes to:

   ```
   http://localhost:47831
   ```

   frpc.toml:

   ```
   serverAddr = "YOUR-SERVER"
   serverPort = 7000
   auth.token = "YOUR-SECRET"

   [[proxies]]
   name = "fluidlink"
   type = "tcp"
   localIP = "127.0.0.1"
   localPort = 47831
   remotePort = 47831
   ```

   rathole client.toml:

   ```
   [client]
   remote_addr = "YOUR-SERVER:2333"

   [client.services.fluidlink]
   token = "YOUR-SECRET"
   local_addr = "127.0.0.1:47831"
   ```

2. **Give it a web address on your server.** Pangolin does this by itself. With frp or rathole, your server’s web server adds the https:// address. These are settings for Caddy. Keep port 47831 closed to the outside on the server.

   Caddyfile on the server:

   ```
   link.YOUR-DOMAIN {
     reverse_proxy 127.0.0.1:47831
   }
   ```

3. **Enter the address.** Type or paste it. FluidLink checks that it really leads to this computer.

## Your own domain and web server

Advanced. Opens a port on your router.

1. **This opens your home network.** It needs an open port on your router, and people can see your home’s internet address. Cloudflare avoids both. Strangers can knock, although FluidLink gives them nothing.

2. **Send port 443 to this computer.** In your router’s settings, forward it to this computer, where your web server runs.

   Port:

   ```
   443
   ```

3. **Add this to your web server.** Ready-made settings for Caddy on this computer.

   Caddyfile:

   ```
   link.YOUR-DOMAIN {
     reverse_proxy 127.0.0.1:47831
   }
   ```

4. **Enter the address.** Type or paste it. FluidLink checks that it really leads to this computer.

## What's going wrong?

- **It works at home but not away.** Your devices need a way to meet when you’re out, and one computer at home has to stay on.
- **It keeps asking for my PIN.** FluidLink locks after you leave it. You can make that time longer.
- **It never connects to the right computer.** If another computer answers at an address, FluidLink stops before sending anything. The test shows where.
- **My web address stopped working.** The tunnel may have stopped, or its provider may be blocking FluidLink (Cloudflare’s Bot Fight Mode can). The guide checks the address again.
- **Sending files stops partway.** Very slow connections can cut off big files. Send them again on your home network.
- **The shared screen doesn’t work away.** Controlling the phone’s screen needs your home network or a USB cable.
- **I lost a device.** Cut it off now, on each of your other devices. They keep working.
- **I want to change how I connect.** Pick a new way. Your devices stay linked.
