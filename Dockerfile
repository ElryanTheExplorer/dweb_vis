FROM alpine:3.19
ARG PB_VERSION=0.23.4
RUN apk add --no-cache unzip ca-certificates curl \
  && curl -Lo /tmp/pb.zip \
     "https://github.com/pocketbase/pocketbase/releases/download/v${PB_VERSION}/pocketbase_${PB_VERSION}_linux_amd64.zip" \
  && unzip /tmp/pb.zip pocketbase -d /pb \
  && rm /tmp/pb.zip \
  && chmod +x /pb/pocketbase

COPY pb_public /pb/pb_public

VOLUME /pb/pb_data
EXPOSE 8090

CMD ["/pb/pocketbase", "serve", "--http=0.0.0.0:8090"]
