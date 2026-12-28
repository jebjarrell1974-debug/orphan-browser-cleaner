"""Stands in for a browser: listens on the port in its own arguments until it is stopped."""
import socket, sys, time
port = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--remote-debugging-port=")), None)
if port is not None:
    s = socket.create_server(("127.0.0.1", port)); s.listen()
time.sleep(120)
