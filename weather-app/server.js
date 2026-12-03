
const http = require("http");
const fs = require("fs");
const path = require("path");

const files = {
    "/": [
        path.join(__dirname, "index.html"),
        "text/html; charset=utf-8"
    ],

    "/lodash.js": [
        require.resolve("lodash/lodash.min.js"),
        "application/javascript"
    ]
};

http.createServer((req, res) => {

    const file = Object.hasOwn(files, req.url)
        ? files[req.url]
        : null;

    if (!file) {
        res.writeHead(404);
        return res.end("Not found");
    }

    fs.readFile(file[0], (error, data) => {

        if (error) {
            res.writeHead(500);
            return res.end("Unable to load file");
        }

        res.writeHead(200, {
            "Content-Type": file[1]
        });

        res.end(data);
    });

}).listen(80, "0.0.0.0");
