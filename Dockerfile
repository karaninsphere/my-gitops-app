FROM nginx:alpine

# Copy custom index page
COPY index.html /usr/share/nginx/html/

# Expose port 80
EXPOSE 80

# Health check for Cloud Run
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost/ || exit 1