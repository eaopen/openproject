ARG BASE=openproject/openproject@sha256:b7c5caeff6ef5f66799a79deaab1f8cbee6d61fa0709ff0c9a59b0582012b385
FROM ${BASE}
ARG REVISION
LABEL org.opencontainers.image.title="OpenEA Project" \
      org.opencontainers.image.source="https://github.com/eaopen/openproject" \
      org.opencontainers.image.revision="${REVISION}" \
      org.opencontainers.image.version="18.0.0-beta.1" \
      org.opencontainers.image.licenses="GPL-3.0-only" \
      org.opencontainers.image.description="Independent performance fork based on OpenProject 18.0.3 (9d1ffe483b2ed987d8b24d869cf4a0691314d3e8)"
COPY --chown=app:app app/components/activities/item_component.rb /app/app/components/activities/item_component.rb
COPY --chown=app:app app/components/activities/item_subtitle_component.rb /app/app/components/activities/item_subtitle_component.rb
COPY --chown=app:app app/models/activities/fetcher.rb /app/app/models/activities/fetcher.rb
COPY --chown=app:app lib/api/v3/activities/activity_eager_loading_wrapper.rb /app/lib/api/v3/activities/activity_eager_loading_wrapper.rb
COPY --chown=app:app lib_static/plugins/acts_as_journalized/lib/journal_formatter/base.rb /app/lib_static/plugins/acts_as_journalized/lib/journal_formatter/base.rb
