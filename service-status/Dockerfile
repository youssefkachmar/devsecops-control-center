FROM node:24-alpine

WORKDIR /app

RUN npm init -y
RUN npm install --save-exact --ignore-scripts --no-audit --no-fund lodash@4.17.11

COPY server.js .

EXPOSE 80

CMD ["node", "server.js"]