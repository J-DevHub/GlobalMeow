FROM golang:1.23-alpine AS builder

WORKDIR /src
RUN apk add --no-cache git ca-certificates tzdata

COPY server/go.mod server/go.sum* ./
RUN go mod download || true

COPY server/ ./
RUN go mod tidy && CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /out/globalmeow-server ./cmd/globalmeow-server

FROM alpine:3.21
RUN apk add --no-cache ca-certificates tzdata
WORKDIR /app
COPY --from=builder /out/globalmeow-server /app/globalmeow-server
COPY server/VERSION /app/VERSION

VOLUME ["/data"]
EXPOSE 8080
ENTRYPOINT ["/app/globalmeow-server"]
