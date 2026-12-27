start-exporter:
	TRANSMISSION_HOST=http://localhost:9091 \
	TRANSMISSION_USER=admin \
	TRANSMISSION_PASSWORD=password \
	PORT=2112 \
	EXPORT_TORRENT_LEVEL_METRICS=true \
	go run ./cmd/exporter/main.go

build-exporter:
	go build ./cmd/exporter

DOCKER_USERNAME ?= jdumbell92
IMAGE_NAME ?= transmission-exporter
IMAGE_REPO ?= $(DOCKER_USERNAME)/$(IMAGE_NAME)
PLATFORMS ?= linux/amd64,linux/arm64

# Version is derived from git tags (e.g. v1.2.3). Override with VERSION=... if needed.
VERSION ?= $(shell git describe --tags --always --dirty)
COMMIT ?= $(shell git rev-parse --short HEAD)

# A release version is exactly vMAJOR.MINOR.PATCH on a clean, tagged commit.
IS_RELEASE := $(shell echo '$(VERSION)' | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$$' && echo yes)
SEMVER := $(patsubst v%,%,$(VERSION))
SEMVER_MINOR := $(word 1,$(subst ., ,$(SEMVER))).$(word 2,$(subst ., ,$(SEMVER)))
SEMVER_MAJOR := $(word 1,$(subst ., ,$(SEMVER)))

DOCKER_BUILD_ARGS = --platform $(PLATFORMS) -f cmd/exporter/Dockerfile \
	--build-arg VERSION=$(VERSION) --build-arg COMMIT=$(COMMIT)

# Release: X.Y.Z, X.Y, X, latest and sha-<commit>. Otherwise: sha-<commit> only.
ifeq ($(IS_RELEASE),yes)
DOCKER_TAGS = -t $(IMAGE_REPO):$(SEMVER) -t $(IMAGE_REPO):$(SEMVER_MINOR) -t $(IMAGE_REPO):$(SEMVER_MAJOR) -t $(IMAGE_REPO):latest -t $(IMAGE_REPO):sha-$(COMMIT)
else
DOCKER_TAGS = -t $(IMAGE_REPO):sha-$(COMMIT)
endif

docker-buildx-setup:
	docker buildx inspect multiplatform > /dev/null 2>&1 || docker buildx create --name multiplatform --use --bootstrap

docker-build-exporter: docker-buildx-setup
	docker buildx build $(DOCKER_BUILD_ARGS) $(DOCKER_TAGS) .

# Only pushes from a clean, tagged commit (vX.Y.Z). Use FORCE=1 to push a dev build (sha tag only).
docker-push-exporter: docker-buildx-setup
	@if [ "$(IS_RELEASE)" != "yes" ] && [ -z "$(FORCE)" ]; then \
		echo "Refusing to push: VERSION '$(VERSION)' is not a clean vX.Y.Z tag. Tag the commit or set FORCE=1."; \
		exit 1; \
	fi
	docker buildx build $(DOCKER_BUILD_ARGS) $(DOCKER_TAGS) --push .

docker-build-push-exporter: docker-push-exporter

print-version:
	@echo "version=$(VERSION) release=$(IS_RELEASE)"
	@echo "tags: $(DOCKER_TAGS)"

fmt:
	gofmt -w .

vet:
	go vet ./...

test:
	go test ./... -race
