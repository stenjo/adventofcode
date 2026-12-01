import fetch from 'node-fetch';

export class AoCData {

    url = ''
    data: string;

    constructor(day: number) { 
        this.url = 'https://adventofcode.com/2022/day/'+day+'/input'
        this.data = ''
    }

    async GetString() {
        this.data = await getData(this.url);
    }
}
export async function getData(url: string):Promise<any> {
    let body: string = ''
        const session = process.env.AOC_SESSION;
        if (!session) {
            throw new Error('AOC_SESSION must contain your Advent of Code session cookie value');
        }

        const requestUrl = new URL(url);
        if (requestUrl.origin !== 'https://adventofcode.com') {
            throw new Error('Authenticated requests must use https://adventofcode.com');
        }

        const response = await fetch(url, {
            method: 'GET',
            headers: { 
                'Content-Type': 'application/text',
                'Cookie': `session=${session}`,
            },
        }).then((data) => {

            body = data.text() as unknown as string;      
        });
    return body;
}