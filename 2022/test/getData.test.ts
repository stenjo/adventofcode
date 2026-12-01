import fetch from "node-fetch";
import { getData } from "../src/getData";

jest.mock("node-fetch", () => jest.fn());

describe("getData security", () => {
    const originalSession = process.env.AOC_SESSION;

    afterEach(() => {
        jest.clearAllMocks();
        if (originalSession === undefined) {
            delete process.env.AOC_SESSION;
        } else {
            process.env.AOC_SESSION = originalSession;
        }
    });

    it("requires an Advent of Code session", async () => {
        delete process.env.AOC_SESSION;

        await expect(getData("https://adventofcode.com/2022/day/1/input"))
            .rejects.toThrow("AOC_SESSION");
        expect(fetch).not.toHaveBeenCalled();
    });

    it("does not send the session to another host", async () => {
        process.env.AOC_SESSION = "test-session";

        await expect(getData("https://example.com/input"))
            .rejects.toThrow("Authenticated requests must use https://adventofcode.com");
        expect(fetch).not.toHaveBeenCalled();
    });
});
