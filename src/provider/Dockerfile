# qtcloud-connect provider：Go 静态构建（无 cgo）+ 非 root 运行
FROM golang:1.26-alpine AS build
WORKDIR /src
ENV GOPROXY=https://goproxy.cn,direct \
    CGO_ENABLED=0
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN go build -trimpath -ldflags="-s -w" -o /out/qtcloud-connect-provider ./cmd/server

FROM alpine:3.20
RUN adduser -D -u 10001 app
COPY --from=build /out/qtcloud-connect-provider /usr/local/bin/qtcloud-connect-provider
USER app
EXPOSE 8000
ENTRYPOINT ["/usr/local/bin/qtcloud-connect-provider"]
