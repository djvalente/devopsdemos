apiVersion: v1
kind: ConfigMap
metadata:
  name: flask-app
  namespace: default
data:
  app.py: |
    from flask import Flask, request
    import socket, datetime

    app = Flask(__name__)
    _buffer = []

    @app.route("/")
    def index():
        return (
            f"Host: {socket.gethostname()}\n"
            f"Time: {datetime.datetime.now().isoformat()}\n"
            f"Client: {request.remote_addr}\n"
        )

    @app.route("/health")
    def health():
        return "ok"

    @app.route("/api")
    def api():
        _buffer.append(bytearray(2 * 1024 * 1024))  # 2Mi per request
        return f"Allocated {len(_buffer)}Mi total\n"

    if __name__ == "__main__":
        app.run(host="0.0.0.0", port=80)
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: onprem-web
  namespace: default
spec:
  replicas: ${replicas}
  selector:
    matchLabels:
      app: onprem-web
  template:
    metadata:
      labels:
        app: onprem-web
    spec:
      containers:
      - name: flask
        image: python:3.12-slim
        command: ["sh", "-c", "pip install -q flask && python /app/app.py"]
        ports:
        - containerPort: 80
        volumeMounts:
        - name: app-code
          mountPath: /app
        resources:
          requests:
            memory: "64Mi"
            cpu: "50m"
          limits:
            memory: "64Mi"
            cpu: "50m"
      volumes:
      - name: app-code
        configMap:
          name: flask-app
---
apiVersion: v1
kind: Service
metadata:
  name: onprem-web
  namespace: default
spec:
  type: NodePort
  selector:
    app: onprem-web
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30080
