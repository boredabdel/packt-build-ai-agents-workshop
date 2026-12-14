"""Quick CLI test harness for Lab 1 (runs completely locally against LM Studio)."""

import asyncio
from google.adk.runners import Runner
from google.adk.sessions import InMemorySessionService
from google.genai import types

from currency_agent import root_agent


async def main() -> None:
    session_service = InMemorySessionService()
    runner = Runner(
        agent=root_agent,
        app_name="lab1_currency_app",
        session_service=session_service,
    )
    session = await session_service.create_session(
        app_name="lab1_currency_app",
        user_id="workshop_user",
    )

    prompts = [
        "Remember that my home currency is EUR.",
        "How much is 100 USD in my home currency today?",
    ]

    for prompt in prompts:
        print(f"\nUser: {prompt}")
        content = types.Content(role="user", parts=[types.Part(text=prompt)])
        async for event in runner.run_async(
            user_id="workshop_user",
            session_id=session.id,
            new_message=content,
        ):
            if event.is_final_response() and event.content and event.content.parts:
                texts = [
                    p.text
                    for p in event.content.parts
                    if getattr(p, "text", None) and not getattr(p, "thought", False)
                ]
                print(f"Agent: {' '.join(texts) or event.content.parts[-1].text}")


if __name__ == "__main__":
    asyncio.run(main())
