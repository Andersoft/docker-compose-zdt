# Use a slim Node.js image
FROM node:20-alpine

# Install curl so the health check can run
RUN apk add --no-cache curl

# Create app directory
WORKDIR /usr/src/app

# Copy the app script
COPY app.js .

# Expose the internal port
EXPOSE 3000

# Start the application
CMD [ "node", "app.js" ]